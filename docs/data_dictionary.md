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