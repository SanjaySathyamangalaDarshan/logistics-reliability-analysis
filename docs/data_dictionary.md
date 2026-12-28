# Data Dictionary

## Raw Olist Tables
| Table | Rows | One row per | Key columns |
|---|---|---|---|
| `raw_orders` | 99,441 | order | `order_id` (unique), `customer_id`, `order_status`, 5 timestamp columns |
| `raw_order_items` | 112,650 | item in an order | `order_id` + `order_item_id`, `product_id`, `seller_id`, `price`, `freight_value` |
| `raw_customers` | 99,441 | `customer_id` (one per order) | `customer_unique_id` = real person (96,096) |
| `raw_sellers` | 3,095 | seller | `seller_id`, zip prefix, city, state |
| `raw_order_reviews` | 99,224 | review (98,673 distinct orders) | `review_id`, `order_id`, `review_score` |
| `raw_order_payments` | 103,886 | payment record | `order_id`, `payment_type`, `payment_value` |
| `raw_products` | 32,951 | product | `product_id`, category, weight, dimensions |
| `raw_geolocation` | 1,000,163 | lat/lng point (19,015 zip prefixes) | zip prefix, `lat`, `lng` |
| `raw_category_translation` | 71 | category | Portuguese name, English name |

## Clean & Enriched Tables 
| Table | Rows | One row per | Key columns & filtering rules |
|---|---|---|---|
| `clean_orders` | 96,203 | delivered order in active window | `order_id`, `customer_id`, 5 cast `TIMESTAMP` columns, `delivery_days`, `delay_days`, `is_delayed`, `approval_hours`, `handover_days`, `transit_days`, `stage_valid`. Filtered to `order_status = 'delivered'`, non-null delivery date, and `purchase_ts` in `2017-01-01` to `2018-08-31` (`8.13%` delayed; `94,819` with `stage_valid = TRUE`). |
| `clean_reviews` | 98,673 | order (`order_id`) | `order_id`, `review_score` (`INT`), `answered_ts` (`TIMESTAMP`). Deduplicated from `99,224` raw reviews keeping the latest `review_answer_timestamp` per order. |
| `clean_geolocation` | 19,015 | zip code prefix (`zip_prefix`) | `zip_prefix`, averaged `lat`, averaged `lng`. Collapsed from `1,000,163` raw points to prevent join fan-out. |
| `orders_enriched` | 94,931 | single-seller delivered order | All `clean_orders` columns + `customer_unique_id`, `customer_state`, `customer_zip`, `seller_state`, `seller_zip`, `route` (`seller_state > customer_state`), `items`, `item_value`, `freight_value`, `review_score`. Excludes `1,278` multi-seller orders (`8.22%` delayed; `93,599` with `stage_valid = TRUE`). |

## Scania APS Failure Data (Raw Files, Added Day 4)
| File | Rows | Columns | Notes |
|---|---|---|---|
| `aps_failure_training_set.csv` | 60,000 | 171 | 59,000 `neg`, 1,000 `pos` (1.67%) |
| `aps_failure_test_set.csv` | 16,000 | 171 | 15,625 `neg`, 375 `pos` (2.34%); used as the simulated unseen fleet |

- **`class`:** Target variable (`neg` = no air pressure system failure, `pos` = APS failure).
- **Features:** 170 anonymised numeric sensor features (names like `aa_000`, including histogram-style binned counters).
- **Missing values:** Stored as literal text `na` and loaded with `na_values="na"`; 8 columns have over 50% missing values (2 columns over 80% missing; 591 complete rows in training).
- **Cost rule:** **500** per missed failure (False Negative), **10** per unnecessary inspection / false alarm (False Positive).
- **Excluded files:** `_processed` files in `data/scania/` are not used.

## Analysis Views

| View | Grain (One row per) | Key columns | Notes |
|---|---|---|---|
| `v_fulfilment_by_customer_state` | `customer_state` (24 states with ≥ 100 orders; 94,744 of 94,931 orders covered) | `customer_state`, `orders`, `avg_delivery_days`, `median_delivery_days`, `avg_approval_hours`, `avg_handover_days`, `avg_transit_days`, `delay_pct`, `slowest_rank` | Built from `orders_enriched`; stage averages (`approval_hours`, `handover_days`, `transit_days`) filter `stage_valid = TRUE`. Ranked descending by `AVG(delivery_days)`. |
| `v_fulfilment_by_seller_state` | `seller_state` (13 states with ≥ 100 orders; 94,682 of 94,931 orders covered) | `seller_state`, `orders`, `avg_delivery_days`, `median_delivery_days`, `avg_approval_hours`, `avg_handover_days`, `avg_transit_days`, `delay_pct`, `slowest_handover_rank` | Built from `orders_enriched`; stage averages filter `stage_valid = TRUE`. Ranked descending by `AVG(handover_days) FILTER (WHERE stage_valid)`. |
| `v_route_performance` | `route` (`seller_state > customer_state`, 70 routes with ≥ 100 orders; 89,822 of 94,931 orders covered) | `route`, `seller_state`, `customer_state`, `orders`, `delayed_orders`, `delay_pct`, `avg_delivery_days`, `avg_handover_days`, `avg_transit_days`, `pct_of_all_delays`, `late_volume_rank`, `delay_rate_rank` | Built from `orders_enriched`; stage averages filter `stage_valid = TRUE`. `pct_of_all_delays` uses all 7,804 late orders in the network as the denominator. |
| `v_monthly_delay` | Purchase month (`DATE_TRUNC('month', purchase_ts)`, 20 months from Jan 2017 to Aug 2018) | `month`, `orders`, `delayed_orders`, `delay_pct`, `avg_delivery_days`, `delay_pct_3m_rolling`, `mom_change_pts` | Built from `orders_enriched`; `delay_pct_3m_rolling` is an order-weighted 3-month rolling delay rate (`ROWS BETWEEN 2 PRECEDING AND CURRENT ROW`), and `mom_change_pts` is month-over-month percentage-point change. |
| `v_stage_bottleneck_route` | `route` (`seller_state > customer_state`, 69 routes with ≥ 100 valid-stage orders; 88,453 of 93,599 valid orders covered) | `route`, `seller_state`, `customer_state`, `orders`, `approval_days`, `handover_days`, `transit_days`, `approval_excess_days`, `handover_excess_days`, `transit_excess_days`, `bottleneck_stage`, `bottleneck_score_order_days` | Built from `orders_enriched` (`stage_valid = TRUE`); excess days compare route stage averages against same-state or cross-state baselines (`same_state`). Uses a `0.5`-day materiality threshold on maximum excess days to classify `bottleneck_stage` (`transit`, `handover`, `approval`, or `none`). |
| `v_order_distance` | `order_id` (94,461 of 94,931 enriched orders covered; 99.5%) | `order_id`, `distance_km` | Joins `orders_enriched` to `clean_geolocation` on `seller_zip` and `customer_zip` to compute straight-line Haversine distance (`6371` km Earth radius) between zip-prefix centroids. |
| `v_stage_bottleneck_route_dist` | `route` (`seller_state > customer_state`, routes with ≥ 100 valid-stage orders having distance) | `route`, `seller_state`, `customer_state`, `orders`, `avg_km`, `transit_days`, `transit_excess_vs_distance_days`, `handover_excess_days`, `transit_excess_order_days` | Joins `orders_enriched` (`stage_valid = TRUE`) with `v_order_distance` and benchmarks route transit and handover times against 6 straight-line distance bands (`<100 km` to `2500+ km`). |
| `v_monthly_stage` | Purchase month (`DATE_TRUNC('month', purchase_ts)`, 20 months from Jan 2017 to Aug 2018) | `month`, `valid_orders`, `approval_days`, `handover_days`, `transit_days` | Built from `orders_enriched`; stage duration averages filter `stage_valid = TRUE`. |
| `v_delay_drivers` | One row per enriched order (`order_id`, 94,931 rows) | `order_id`, `is_delayed`, `delay_days`, `delivery_days`, `purchase_ts`, `weekday`, `freight_value`, `item_value`, `items`, `weight_g`, `distance_km`, `spike_month` | Combines `orders_enriched` with pre-aggregated order weight (avoiding multi-item join fan-out), `v_order_distance` (99.5% coverage; 0.5% NULL), ISO weekday (`1` = Mon to `7` = Sun), and a shared `spike_month` flag (`2017-11`, `2018-02`, `2018-03`) for Python/Power BI. |

### `fleet_risk.csv` columns

| Column | Type | Description |
|---|---|---|
| `vehicle_id` | text | Simulated truck ID, `T00001` to `T16000` |
| `seller_state` | text | Region, assigned at random with weights equal to each state's share of `orders_enriched` (numpy seed 42). Differences between regions are noise by construction. |
| `risk_score` | decimal | Model failure probability, rounded to 5 decimals |
| `actual_failure` | 0/1 | 1 if the truck failed in the Scania test labels (375 trucks) |
| `risk_rank` | integer | 1 = highest `risk_score` |
| `flagged` | 0/1 | 1 if `risk_score >= 0.006`, the cost-optimal threshold chosen by 5-fold CV on the training set (992 trucks) |
| `risk_tier` | text | `High` = flagged (992); `Medium` = next 10% of trucks by score (1,600); `Low` = the rest (13,408) |
| `outcome` | text | `Caught failure` (366), `False alarm` (626), `Missed failure` (9), `No action needed` (14,999) |

