# Messy Middle Log

Track wrong assumptions, surprising data behaviour, misleading obvious answers, and trade-offs, with dates.

## 2026-12-03 
- **Surprise:** The Scania download contains both raw and `_processed` CSV files. I chose the raw files (`aps_failure_training_set.csv`, `aps_failure_test_set.csv`) so that missing-value handling and preprocessing are my own, documented decisions.
- **Trade-off:** Olist has no carrier ID, so I cannot compare carriers. I will analyse delivery stages (approval, handover, transit) and routes instead. This answers "where are delays happening" but not "which carrier is worst", and I will state that limit in the README.
- **Trade-off:** The Olist and Scania datasets come from different companies, so any link between them is a simulated scenario. I will document the linking logic in `docs/fleet_scenario.md` and label the combined view as a scenario, not a real finding.