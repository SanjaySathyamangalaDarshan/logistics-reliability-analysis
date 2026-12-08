# Messy Middle Log

Track wrong assumptions, surprising data behaviour, misleading obvious answers, and trade-offs, with dates.

## 2026-12-03
- **Surprise:** The Scania download contains both raw and `_processed` CSV files. I chose the raw files (`aps_failure_training_set.csv`, `aps_failure_test_set.csv`) so that missing-value handling and preprocessing are my own, documented decisions.
- **Trade-off:** Olist has no carrier ID, so I cannot compare carriers. I will analyse delivery stages (approval, handover, transit) and routes instead. This answers "where are delays happening" but not "which carrier is worst", and I will state that limit in the README.
- **Trade-off:** The Olist and Scania datasets come from different companies, so any link between them is a simulated scenario. I will document the linking logic in `docs/fleet_scenario.md` and label the combined view as a scenario, not a real finding.

## 2026-12-03
- **Wrong assumption:** I assumed an order with status "delivered" always has a delivery date. 8 delivered orders have none, so they are excluded from delay analysis. The other 2,957 orders missing a delivery date are cancelled or not yet delivered, which is expected.
- **Misleading obvious answer:** A monthly trend over the full date range would show a "launch" in 2016 and a sharp "collapse" in Sep-Oct 2018 (16 and 4 orders). Both are artefacts of how the dataset was sampled, not real business changes. November 2016 is missing entirely.
- **Decision:** Analysis window is 2017-01 to 2018-08 (20 months). This excludes 349 orders (0.35%).
- **Surprise:** `customer_id` is created per order, not per person. There are 96,096 real customers (`customer_unique_id`) across 99,441 orders, so customer-level counts must use `customer_unique_id`.
- **To test:** November 2017 has the highest volume (7,544 orders), likely Black Friday. I will test whether it drives delays on Day 8.

## 2026-12-04
- **Misleading obvious answer:** I expected timestamps to follow purchase, approval, carrier pickup, delivery. In 1,350 delivered orders (1.4%) the carrier pickup is logged before approval, and in 19 the delivery is logged before pickup. Using them for stage analysis would give negative durations.
- **Surprise:** About two thirds of the carrier-before-approval cases (897 of 1,350) are within one day, which looks like logging lag. But 453 are further out, and the worst is 171 days, which is clearly a data error. The average gap (-1.03 days) hides this spread.
- **Decision:** I keep all 96,203 orders for delay-rate analysis (it uses only purchase, delivered and estimated dates) and flag 1,384 orders (1.44%) with `stage_valid = false`. Bottleneck analysis uses only orders with `stage_valid = true` (93,599 in the final `orders_enriched` table). Dropping the flagged orders entirely would have discarded valid delay data.
- **Decision:** An order can contain items from several sellers, which makes "its route" ambiguous. 1,278 of 98,666 orders (1.3%) are multi-seller. I keep single-seller orders only, so `orders_enriched` has 94,931 rows (1,272 fewer than `clean_orders`). I checked that the delay rate barely moves (8.13% to 8.22%), so the exclusion does not bias the results.

## 2026-12-05
- **Misleading obvious answer:** With 98% of trucks not failing, a model that never flags anything looks 98% accurate. By cost it is the wrong benchmark: on the test set, never flagging costs 187,500 but inspecting every truck costs only 156,250. The model must beat 156,250, not 187,500.
- **Surprise:** The cheaper dumb strategy flips between datasets. In training (1.67% failures) never flagging is cheaper (500,000 vs 590,000), in test (2.34%) flagging everyone is cheaper. Inspection pays off when failure probability exceeds 10/(500+10) = 1.96%, so the best threshold depends on the failure rate and I will not assume the training rate holds in production.
- **Surprise:** Only 591 of 60,000 training rows (about 1%) have no missing values, and 8 columns are over 50% missing (2 over 80%). Dropping incomplete rows is not an option, so I will impute and decide on Day 10 whether to drop the most-missing columns.
- **Decision:** The Scania test set (16,000 trucks) is used as the simulated fleet because the model never trains on it. Vehicles are assigned to regions by a seeded random draw weighted by order share, so regional risk differences in the dashboard describe the scenario and not real regions. Documented in `docs/fleet_scenario.md`.

## 2026-12-08
- **Misleading obvious answer:** Ranking states by delivery time suggests AM, AL and PA are the worst regions. But the slowest state (AM, 26.4 days) is late only 4.14% of the time, while AL (24.6 days) is late 24.11%. AM is promised 45.3 days and AL only 32.5, so slow is not the same as late. The dashboard will show delivery days and delay rate side by side.
- **Wrong assumption:** I first explained delay rates by the gap between promised and actual delivery days (the cushion). That fits AM and RO, but RJ and SP have about the same cushion (10.9 vs 10.2 days) and RJ is late 13.64% of the time vs 5.97%. The difference is spread: RJ's std dev is 11.6 days vs 6.7 in SP. Cushion divided by std dev correlates -0.83 with delay rate across 24 states, but because that ratio is essentially a z-score of the promised date, the correlation is partly built in. I use it to describe the two levers (margin and consistency), not as proof of a cause.
- **Surprise:** Handover is flat across customer states (2.3 to 3.1 days), so regional differences come almost entirely from carrier transit (5.6 days in SP to 23.5 in AM).
- **Misleading obvious answer:** Ranking seller states by handover puts MA first (4.7 days, 23.20% late), which suggests slow sellers drive delays. Outside MA that is not true: PE has the fastest handover (1.7 days) and a 4.50% delay rate, while PR and RS (3.1 days) are late 6.64% and 4.38%.
- **Wrong assumption:** I expected SP-origin orders to look late because SP sellers ship across the whole country. Splitting by same-state vs cross-state shows SP is later within both groups (6.30% vs 4.90% same-state, 10.99% vs 6.88% cross-state), even though SP has a lower cross-state share than other origins (55% vs 86%). The same-vs-cross gap itself is real (7.9 vs 14 to 16 days regardless of origin), but it does not explain SP.
- **Decision:** Priorities differ by metric. By delay rate: CE, BA, AL, MA. By share of late orders: SP (30.5%) and RJ (21.2%). RJ leads the brief (12.8% of orders, 21.2% of delays), followed by BA, CE and ES. MA sellers are a targeted fix (388 orders, about 1% of late orders). SP is large but not unusually late overall.
- **Decision:** For RJ, BA and CE the problem is consistency (a long tail of very slow orders), so the action is to target the slowest orders and not to speed up all deliveries. SP sellers shipping to other states (39.1% of orders, 52.2% of late orders, from the check above) are the main segment for Day 6.

