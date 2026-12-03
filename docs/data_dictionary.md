# Data Dictionary (raw Olist tables)

| Table | Rows | One row per | Key columns |
|---|---|---|---|
| raw_orders | 99,441 | order | order_id (unique), customer_id, order_status, 5 timestamp columns |
| raw_order_items | 112,650 | item in an order | order_id + order_item_id, product_id, seller_id, price, freight_value |
| raw_customers | 99,441 | customer_id (one per order) | customer_unique_id = real person (96,096) |
| raw_sellers | 3,095 | seller | seller_id, zip prefix, city, state |
| raw_order_reviews | 99,224 | review (98,673 distinct orders) | review_id, order_id, review_score |
| raw_order_payments | 103,886 | payment record | order_id, payment_type, payment_value |
| raw_products | 32,951 | product | product_id, category, weight, dimensions |
| raw_geolocation | 1,000,163 | lat/lng point (19,015 zip prefixes) | zip prefix, lat, lng |
| raw_category_translation | 71 | category | Portuguese name, English name |

