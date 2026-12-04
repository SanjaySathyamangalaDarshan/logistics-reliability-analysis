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