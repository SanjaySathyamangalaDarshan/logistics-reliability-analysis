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
- **Delays are concentrated in time.** Nov 2017, Feb 2018 and Mar 2018 hold 45.8% of all late orders (3,577 of 7,804) from 21.7% of orders. Those three months were 17.35% late; the other 17 months were 5.69% (8.22% overall). Nov 2017 coincides with a volume peak (+63% orders vs October); Feb and Mar 2018 do not. The spike months were identified after looking at the monthly data.
- **The spike-month slowdown is carrier transit.** Versus Oct 2017, transit rose 2.7 days (Nov), 5.0 (Feb) and 4.6 (Mar) while seller handover moved by 0.5 days or less, and the order mix in those months was normal. Promised delivery stayed at 22 to 25 days, so the average cushion fell from about 11 days to 5.6-7.5. The data does not show what caused the slowdown.
- **Carrier transit is 74% of delivery time.** Regional gaps come almost entirely from transit (SP 5.6 days vs AM 23.5), since handover is flat across customer states (2.3 to 3.1 days). Delivery is fastest in SP (8.8 days) and slowest in northern and north-eastern states (AM 26.4, AL 24.6, PA 23.8).
- **Delay rate depends on both the promised margin and how consistent delivery is.** Customer states whose average cushion is small relative to the spread of delivery times (AL, MA, CE, BA, RJ) are late 11 to 24% of the time; states with a large margin (SP, MG, PR) are late 5 to 7%. This ratio is essentially a z-score of the promised date, so the fit is partly built in.
- **Distance matters.** Cross-state orders take 15.2 days vs 7.9 within a state and make up about 73% of late orders. SP sellers shipping to other states are 39% of orders but about 52% of late orders.
- **By customer state, SP (30.5%) and RJ (21.2%) hold about half of all late orders.** RJ is the clearest target: 12.8% of orders but 21.2% of delays.
- **By route, SP > RJ is the clearest problem:** about 500 to 600 excess late orders (6.5 to 7.7% of all late orders, depending on whether routes are compared with the network average or the cross-state average), followed by SP > BA, SP > ES and SP > CE. The ten worst routes hold only about 13 to 16% of excess late orders, so delays are spread across the network. 737 of SP > RJ's 1,258 late orders fall in the three spike months (39.99% late vs 8.42% in the other months).
- **SP-origin shipments to other states are late more often than other origins to the same destinations, mostly in the spike months.** 79% of the excess (786 of 996 late orders) falls in Nov 2017, Feb 2018 and Mar 2018 (26.32% late vs 16.54% expected). In the other 17 months the gap is small (6.47% vs 5.73%) and comes from tighter promises on equally fast deliveries; in the spike months SP orders were also 2.12 days slower.
- **Seller handling is a small, targeted problem.** SP ships about 71% of orders and seller handover is flat (1.7 to 3.1 days) except in MA (4.7 days, 23.20% late, 388 orders).
![Delay rate by purchase month](images/delay_by_month.png)
*Three months (Nov 2017, Feb and Mar 2018, shaded) hold 45.8% of late orders.*
![Delay rate by distance band](images/delay_by_distance.png)
*Distance matters mainly in the spike months: about 6% late under 100 km, 17-27% beyond; in normal months only a mild rise beyond 1,000 km.*
![Delay rate by weekday](images/delay_by_weekday.png)
*Orders placed early in the week are late slightly more often; the effect is small next to the month effect.*
- **Late delivery is strongly associated with bad reviews, and the effect is non-linear.** Average review score is 4.32 on time, 3.77 at 1-3 days late, 2.32 at 4-7 days and 1.73 at 8+ days. The drop holds outside the spike months (4.33 vs 2.81 in normal months). Late orders are 8.1% of reviewed orders but 35.5% of 1-2 star reviews; the other 64.5% come from on-time orders.
- **Estimates are heavily padded, and padding hides dissatisfaction.** 58.9% of orders arrive 10+ days early. Among on-time orders, the average review falls from 4.45 (under 7 days) to 3.93 (21+ days), so on-time rate alone is a misleading KPI; the dashboard shows delivery days next to it.

![Review score by lateness](images/review_by_lateness.png)
*Average review score falls sharply once an order is more than 3 days late.*
- **Predictive maintenance (tuned, 5-fold CV thresholds):**

| Strategy / model | Threshold | Caught (of 375) | Missed | False alarms | Recall | Precision | Test cost |
|---|---|---|---|---|---|---|---|
| Never flag (reactive) | n/a | 0 | 375 | 0 | 0 | n/a | 187,500 |
| Inspect every truck | n/a | 375 | 0 | 15,625 | 1.000 | 0.023 | 156,250 |
| Logistic regression | 0.015 | 351 | 24 | 464 | 0.936 | 0.431 | 16,640 |
| Random forest | 0.055 | 364 | 11 | 403 | 0.971 | 0.475 | 9,530 |
| Gradient boosting (final) | 0.006 | 366 | 9 | 626 | 0.976 | 0.369 | 10,760 |

*Gradient boosting moved from an initial grid-edge 0.005 (test cost 9,360) to 0.006 after extending the grid downward from the training curve; the test cell ran twice, logged for transparency.*

![Cost against threshold](images/cost_vs_threshold.png)

Precision is low by design: a missed failure costs 50x a false alarm, so the cost-optimal threshold flags generously. Gradient boosting was chosen by the rule fixed in advance (lowest cross-validated cost). Random forest had a slightly lower test cost (9,530 vs 10,760), but the tree models are within noise of each other, so the pre-set rule stands.
- **Fleet risk tiers:** the 992 High-risk trucks (6.2% of the fleet) contain 366 of the 375 failures (36.9% failure rate); the other 15,008 trucks contain 9. Medium and Low tiers fail at 0.44% and 0.01%, so inspection effort can be focused on the High tier.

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
- Features are anonymised, so the model's signals cannot be interpreted physically; the test set has 375 failures, so cost differences of a few hundred are noise; the 500 and 10 costs are the dataset's rule with no stated currency

## Status
On progress