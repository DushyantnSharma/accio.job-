-- MySQL 8.0. Keep orders_clean.csv, stores_clean.csv, experiment_assignment_clean.csv,
-- cost_rider_by_hour_clean.csv and the ORIGINAL orders.csv in one folder. Run from the folder holding the cleaned CSVs: mysql --local-infile=1 < vibe_queries.sql
CREATE DATABASE IF NOT EXISTS qc; USE qc;
DROP TABLE IF EXISTS orders_raw, orders, stores, experiment_assignment, rider_cost, o;
CREATE TABLE orders (order_id VARCHAR(20), customer_id VARCHAR(20), store_id VARCHAR(10), rider_id VARCHAR(10),
  city VARCHAR(20), created_at DATETIME, source_system VARCHAR(20), status VARCHAR(12), gmv DECIMAL(12,2),
  discount DECIMAL(10,2), delivery_fee DECIMAL(10,2), promised_minutes INT, delivered_minutes DECIMAL(6,1),
  is_test TINYINT, is_redundant_copy TINYINT, KEY(order_id), KEY(customer_id));
LOAD DATA LOCAL INFILE 'orders_clean.csv' INTO TABLE orders FIELDS TERMINATED BY ',' LINES TERMINATED BY '\n' IGNORE 1 LINES
(order_id,customer_id,store_id,rider_id,city,@ts,@d,source_system,status,gmv,discount,delivery_fee,@promo,
 promised_minutes,@dm,@test,@near,@copy,@flag)
SET created_at=STR_TO_DATE(LEFT(@ts,19),'%Y-%m-%dT%H:%i:%s'), delivered_minutes=NULLIF(@dm,''),
    is_test=(@test='True'), is_redundant_copy=(@copy='True');
CREATE TABLE stores (store_id VARCHAR(10) PRIMARY KEY, city VARCHAR(20), night_enabled VARCHAR(5));
LOAD DATA LOCAL INFILE 'stores_clean.csv' INTO TABLE stores FIELDS TERMINATED BY ',' IGNORE 1 LINES;
CREATE TABLE experiment_assignment (customer_id VARCHAR(20) PRIMARY KEY, experiment_group VARCHAR(20), assigned_at DATE);
LOAD DATA LOCAL INFILE 'experiment_assignment_clean.csv' INTO TABLE experiment_assignment FIELDS TERMINATED BY ',' IGNORE 1 LINES;
CREATE TABLE rider_cost (hour INT PRIMARY KEY, cost DECIMAL(8,2));
LOAD DATA LOCAL INFILE 'cost_rider_by_hour_clean.csv' INTO TABLE rider_cost FIELDS TERMINATED BY ',' IGNORE 1 LINES;

-- One row per real order. Night = 00:00-03:59 IST; launch = 2026-09-28 00:00.
-- Refunds are attached to their original order, not dated by the refund row.
CREATE TABLE o AS
SELECT b.*, COALESCE(r.refund,0) AS refund,
       IF(HOUR(b.created_at)<4,'night','day') AS period,
       b.created_at >= '2026-09-28' AS post
FROM orders b
LEFT JOIN (SELECT LEFT(order_id, LENGTH(order_id)-2) AS order_id, -SUM(gmv) AS refund FROM orders
           WHERE order_id LIKE '%-R' AND is_redundant_copy=0 AND is_test=0 GROUP BY 1) r USING (order_id)
WHERE b.order_id NOT LIKE '%-R' AND b.is_redundant_copy=0 AND b.is_test=0;
ALTER TABLE o ADD KEY(customer_id);

-- Q1. Delivered orders
SELECT COUNT(*) AS delivered_orders FROM o WHERE status='DELIVERED';

-- Q2. Net GMV by city since launch, ranked
SELECT city, SUM(gmv-refund) AS net_gmv FROM o WHERE post AND status='DELIVERED' GROUP BY city ORDER BY net_gmv DESC;

-- Q3. Night order share (%)
SELECT ROUND(100*AVG(period='night'),2) AS night_share_pct FROM o WHERE post AND status='DELIVERED';

-- Q4. Average order value, night and day
SELECT period, ROUND(AVG(gmv),2) AS aov FROM o WHERE post AND status='DELIVERED' GROUP BY period;

-- Q5. On-time %, night and day
SELECT period, ROUND(100*AVG(delivered_minutes<=promised_minutes),2) AS on_time_pct
FROM o WHERE post AND status='DELIVERED' GROUP BY period;

-- Q6. Contribution margin per order. Replace the NULLs (take rate as a fraction, e.g. 0.25).
SET @take_rate=NULL, @packaging=NULL, @night_store_cost=NULL;
SET @nights=(SELECT COUNT(DISTINCT DATE(created_at)) FROM o WHERE post);
SELECT o.period,
  (SUM((o.gmv-o.refund)*@take_rate + o.delivery_fee - o.discount - r.cost - @packaging)
   - IF(o.period='night', (SELECT COUNT(*) FROM stores WHERE night_enabled='True')*@nights*@night_store_cost, 0)
  ) / COUNT(*) AS cm_per_order
FROM o JOIN rider_cost r ON r.hour=HOUR(o.created_at)
WHERE o.post AND o.status='DELIVERED' GROUP BY o.period;

-- Q7. City with the lowest margin per night order (uses the Q6 inputs)
SELECT o.city,
  (SUM((o.gmv-o.refund)*@take_rate + o.delivery_fee - o.discount - r.cost - @packaging)
   - (SELECT COUNT(*) FROM stores s WHERE s.city=o.city AND s.night_enabled='True')*@nights*@night_store_cost
  ) / COUNT(*) AS cm_per_night_order
FROM o JOIN rider_cost r ON r.hour=HOUR(o.created_at)
WHERE o.post AND o.status='DELIVERED' AND o.period='night'
GROUP BY o.city ORDER BY cm_per_night_order LIMIT 1;

-- Q8. Night repeat rate
SELECT ROUND(100*AVG(n>=2),2) AS repeat_pct
FROM (SELECT customer_id, COUNT(*) AS n FROM o WHERE post AND period='night' AND status='DELIVERED' GROUP BY customer_id) t;

-- Q9. Refund rate, night and day
SELECT period, ROUND(100*SUM(refund)/SUM(gmv),2) AS refund_rate_pct FROM o WHERE post AND status='DELIVERED' GROUP BY period;

-- Q10 and Q11 use the raw file
CREATE TABLE orders_raw (order_id VARCHAR(20), created_at VARCHAR(30));
LOAD DATA LOCAL INFILE 'orders.csv' INTO TABLE orders_raw FIELDS TERMINATED BY ',' IGNORE 1 LINES (order_id,@a,@b,@c,@d,created_at);

-- Q10. Duplicate rows
SELECT COUNT(*)-COUNT(DISTINCT order_id) AS duplicate_rows FROM orders_raw;

-- Q11. Raw rows with UTC timestamps
SELECT COUNT(*) AS utc_rows FROM orders_raw WHERE created_at LIKE '%Z';

-- Q12. Night orders per assigned user and lift
WITH g AS (
  SELECT e.experiment_group, COUNT(o.order_id)/COUNT(DISTINCT e.customer_id) AS per_user
  FROM experiment_assignment e
  LEFT JOIN o ON o.customer_id=e.customer_id AND o.post AND o.period='night' AND o.status='DELIVERED'
  GROUP BY e.experiment_group)
SELECT f.per_user AS free_delivery, c.per_user AS control, ROUND(100*(f.per_user/c.per_user-1),2) AS lift_pct
FROM g f JOIN g c ON f.experiment_group='free_delivery' AND c.experiment_group='control';
