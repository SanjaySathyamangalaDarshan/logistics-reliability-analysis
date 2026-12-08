# Logistics Reliability Project: Delivery Performance & Predictive Fleet Maintenance

> I connected delivery delays and vehicle breakdown risk into one logistics reliability story, and put a euro value on both.

## Business Question
Where are deliveries delayed, and which vehicles need maintenance before they break down?

## Datasets
- **Olist Brazilian E-Commerce Dataset:** Real order, fulfilment and delivery timestamps across sellers and customer regions. It is Brazilian data, so the method is what transfers to a German logistics network, not the numbers. It has no carrier ID, so the analysis uses delivery stages and routes instead. Link: https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
- **Scania APS Failure Dataset:** Real, anonymised truck sensor data from the UCI Machine Learning Repository, downloaded via Kaggle, with a cost rule: **500** per missed failure, **10** per false alarm. Link: https://www.kaggle.com/datasets/uciml/aps-failure-at-scania-trucks-data-set

## How the Datasets Connect
The two datasets come from different companies, so the link is a simulated fleet scenario, documented in `docs/fleet_scenario.md`. The aim is to show how delivery performance and fleet risk can be analysed together in one view.

## Definitions
- **Delayed:** `order_delivered_customer_date` later than `order_estimated_delivery_date` (delivered orders with a delivery date only)
- **delay_days:** delivered date minus estimated date (positive = late)
- **delivery_days:** delivered date minus purchase date
- **Stages:** approval (purchase to approved), handover (approved to carrier), transit (carrier to customer)
- **Analysis window:** January 2017 to August 2018 (20 months). 2016 and Sep-Oct 2018 have very few orders and would distort trends. This affects 349 orders of any status, 267 of them delivered.
- **Excluded orders:** 8 orders marked delivered have no delivery date and are left out of delay analysis.
- **Customers:** `customer_id` is created per order. Real customers are counted with `customer_unique_id` (96,096 customers across 99,441 orders).

## Tools
- **SQL (PostgreSQL):** Data profiling, cleaning, route and stage bottleneck analysis, views
- **Python:** Root-cause analysis, preprocessing, cost-based predictive maintenance model, fleet risk scoring
- **Excel:** Cost-of-delay model, reactive vs. predictive maintenance comparison in euros, sensitivity analysis
- **Power BI:** Delay performance pages, fleet risk scorecard, KPI cards, slicers

## Key Findings
- Carrier transit is 74% of delivery time. Regional gaps come almost entirely from transit (SP 5.6 days vs AM 23.5), since handover is flat across states (2.3 to 3.1 days).
- Delivery is fastest in SP (8.8 days) and slowest in northern and north-eastern states (AM 26.4, AL 24.6, PA 23.8).
- Delay rate depends on both the promised margin and how consistent delivery is. States whose average cushion is small relative to the spread of delivery times (AL, MA, CE, BA, RJ) are late 11 to 24% of the time; states with a large margin (SP, MG, PR) are late 5 to 7%.
- Two states, SP (30.5%) and RJ (21.2%), produce about half of all late orders. RJ is the clearest target: 12.8% of orders but 21.2% of delays.
- Sellers are concentrated: SP ships about 71% of orders. Seller handover is flat (1.7 to 3.1 days) except in MA (4.7 days, 23.20% late, 388 orders), so seller handling is a small, targeted problem and carrier transit is the large one.
- Distance matters: cross-state orders take 15.2 days vs 7.9 within a state and make up about 73% of late orders. SP sellers shipping to other states are 39% of orders but about 52% of late orders.

## Data Cleaning
| Step | Rows left | Removed | Why |
|---|---|---|---|
| Raw orders | 99,441 | | |
| Delivered with a delivery date | 96,470 | 2,971 | Delay can only be measured for orders that arrived (2,963 not delivered, plus 8 marked delivered with no date) |
| 20-month window (Jan 2017 to Aug 2018) | 96,203 | 267 | Sep to Dec 2016 and Sep to Oct 2018 have very few orders and would distort trends |
| Single-seller orders (`orders_enriched`) | 94,931 | 1,272 | Each order needs one unambiguous seller_state > customer_state route, so orders that cannot be mapped to a single seller are excluded |

The delay rate is 8.13% in `clean_orders` and 8.22% in `orders_enriched`, so the single-seller rule does not bias the results.

**Stage flag:** 1,384 orders in `clean_orders` (1,332 in `orders_enriched`, 1.40%) have missing or out-of-sequence stage timestamps, for example carrier pickup logged before order approval. They stay in all delay-rate analysis. Stage-level bottleneck queries use only `stage_valid = TRUE` (93,599 orders).

## Planned Outputs
- [ ] Cleaned Postgres tables and analytical views (`sql/`)
- [ ] Root-cause and predictive maintenance notebook (`python/`)
- [ ] Fleet risk table `fleet_risk.csv` (`powerbi/`)
- [ ] Cost-of-delay and maintenance policy workbook (`excel/`)
- [ ] Power BI report: `.pbix`, PDF, screenshots (`powerbi/`, `images/`)
- [ ] Data dictionary, fleet scenario notes, messy middle log, case study, one-page brief (`docs/`)

## Project Structure
- `data/`: raw data (not tracked, see download links above)
- `sql/`: queries and views
- `python/`: notebooks
- `excel/`: Excel models
- `powerbi/`: dashboard files and exports
- `docs/`: documentation and write-ups
- `images/`: screenshots

## Limitations
- **Survivorship bias:** Delay analysis requires a confirmed customer delivery date, so cancelled, unavailable and in-progress orders (2,971 rows, 2.99% of raw orders) are excluded. Severe fulfilment failures that never reached the customer are not reflected in the delivered delay rate.
- **Stage timestamps:** About 1.4% of orders have inconsistent stage timestamps and are excluded from stage-level analysis only.
- **Brazilian data:** Olist covers Brazilian sellers and customers, so findings show the method, not German delivery performance.
- **No carrier ID:** Olist has no carrier field, so the analysis compares delivery stages and routes, not carriers.
- **Simulated fleet link:** The delivery and truck datasets come from different companies, so the combined view is a scenario, not a real finding.

## Status
On progress