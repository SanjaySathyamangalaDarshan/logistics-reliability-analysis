# Messy Middle Log

Track wrong assumptions, surprising data behaviour, misleading obvious answers, and trade-offs, with dates.

## 2026-12-03 (Day 1)
- **Surprise:** The Scania download contains both raw and `_processed` CSV files. I chose the raw files (`aps_failure_training_set.csv`, `aps_failure_test_set.csv`) so that missing-value handling and preprocessing are my own, documented decisions.
- **Trade-off:** Olist has no carrier ID, so I cannot compare carriers. I will analyse delivery stages (approval, handover, transit) and routes instead. This answers "where are delays happening" but not "which carrier is worst", and I will state that limit in the README.
- **Trade-off:** The Olist and Scania datasets come from different companies, so any link between them is a simulated scenario. I will document the linking logic in `docs/fleet_scenario.md` and label the combined view as a scenario, not a real finding.

## 2026-12-03 (Day 2)
- **Wrong assumption:** I assumed an order with status "delivered" always has a delivery date. 8 delivered orders have none, so they are excluded from delay analysis. The other 2,957 orders missing a delivery date are cancelled or not yet delivered, which is expected.
- **Misleading obvious answer:** A monthly trend over the full date range would show a "launch" in 2016 and a sharp "collapse" in Sep-Oct 2018 (16 and 4 orders). Both are artefacts of how the dataset was sampled, not real business changes. November 2016 is missing entirely.
- **Decision:** Analysis window is 2017-01 to 2018-08 (20 months). This excludes 349 orders (0.35%).
- **Surprise:** `customer_id` is created per order, not per person. There are 96,096 real customers (`customer_unique_id`) across 99,441 orders, so customer-level counts must use `customer_unique_id`.
- **To test:** November 2017 has the highest volume (7,544 orders), likely Black Friday. I will test whether it drives delays on Day 8.