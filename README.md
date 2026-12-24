# accio.job-
Zippto, a 10-minute grocery app, launched midnight-to-4 AM delivery in 4 cities 8 weeks ago, and waived the delivery fee for a random half of users. The CFO thinks nights burn cash. Growth says they build a habit. Settle it with data.

# Night Delivery Analysis

Data cleaning, MySQL analysis and a dashboard to evaluate a night delivery service in Bengaluru, Mumbai, Gurugram and Hyderabad.

## Project structure

```
├── data/                          # raw CSVs
│   ├── orders.csv
│   ├── customers.csv
│   ├── stores.csv
│   ├── riders.csv
│   ├── experiment_assignment.csv
│   └── cost_rider_by_hour.csv
├── clean.py                       # cleaning pipeline
├── all_12_questions.sql           # MySQL setup and queries
├── night_delivery_dashboard.html  # dashboard (open in a browser)
└── README.md
```

## How to run

You need Python 3 with pandas, and MySQL 8.0 with `local_infile` enabled.

```bash
pip install pandas
python clean.py data cleaned
cp data/orders.csv cleaned/
cd cleaned
mysql --local-infile=1 -u <user> -p -t < ../all_12_questions.sql
```

The script creates and uses a database named `qc`, and replaces its own tables on each run. The queries were tested on MariaDB.

## Data cleaning

- Standardised whitespace and city names (for example `BLR` and `Bombay`).
- Converted timestamps to IST. `legacy_pos` records UTC; `app` timestamps are treated as IST.
- Removed 2,155 duplicate rows and flagged 1,547 cross-system copies (3,702 excluded from analysis).
- Kept refund rows (order IDs ending in `-R`) and flagged discounts larger than GMV.

## Definitions

| Term | Meaning |
|---|---|
| Night | 00:00–03:59 IST (inferred from the data) |
| Launch | 28 September 2026 (inferred from the data) |
| Orders | Delivered, excluding test orders and duplicate copies |
| Net GMV | GMV minus refunds, attributed to the original order |
| AOV | Average GMV before discounts |

## Results

Figures are since launch unless stated.

| Question | Result |
|---|---|
| Delivered orders (all 16 weeks) | 316,981 |
| Night share of orders | 16.89% |
| Night repeat rate | 85.72% |
| Duplicate rows excluded | 3,702 |
| Raw rows in UTC | 102,224 |

| City | Net GMV (₹) |
|---|---|
| Bengaluru | 32,123,771.74 |
| Mumbai | 29,164,027.49 |
| Gurugram | 17,017,372.66 |
| Hyderabad | 16,815,852.52 |

| Metric | Night | Day |
|---|---|---|
| Average order value (₹) | 475.08 | 575.30 |
| On-time delivery | 80.31% | 66.58% |
| Refund rate | 2.72% | 1.81% |
| Rider cost per order (₹) | 58.00 | 34.81 |

**Free delivery experiment:** 0.7467 night orders per assigned user against 0.6501 in control, a 14.86% lift.

**Contribution margin:** not calculated. The data has no revenue share, packaging cost or night store cost. Set these in the SQL file or the dashboard.

## Business scenarios

1. **Free delivery for all:** more orders, but no fee income.
2. **₹25 night fee in all four cities:** the recommended starting point.
3. **₹25 fee, night service in Bengaluru and Mumbai only:** worth considering if store costs are high.

Free delivery beats the fee, before store cost, only if revenue share is above about 51% (with zero packaging cost). Under assumed figures of 25% revenue share and ₹10 packaging, Gurugram and Hyderabad night stores stop covering their cost above about ₹1,300 per store per night.

## Limitations

- The time zone, night hours and launch date are inferred and should be confirmed.
- The experiment covers about eight weeks, so it says little about long-term retention.
- Differences between night and day do not show that night delivery causes them.
- 
