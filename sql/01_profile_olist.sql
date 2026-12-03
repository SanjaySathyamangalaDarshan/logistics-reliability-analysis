-- 1. Checking row counts across all 9 raw tables.

SELECT 'raw_orders' AS table_name, COUNT(*) AS row_count FROM raw_orders
UNION ALL SELECT 'raw_order_items', COUNT(*) FROM raw_order_items
UNION ALL SELECT 'raw_customers', COUNT(*) FROM raw_customers
UNION ALL SELECT 'raw_sellers', COUNT(*) FROM raw_sellers
UNION ALL SELECT 'raw_order_reviews', COUNT(*) FROM raw_order_reviews
UNION ALL SELECT 'raw_order_payments', COUNT(*) FROM raw_order_payments
UNION ALL SELECT 'raw_products', COUNT(*) FROM raw_products
UNION ALL SELECT 'raw_geolocation', COUNT(*) FROM raw_geolocation
UNION ALL SELECT 'raw_category_translation', COUNT(*) FROM raw_category_translation
ORDER BY row_count DESC;

-- RESULTS: 
-- table_name                | row_count

-- raw_geolocation           |   1000163
-- raw_order_items           |    112650
-- raw_order_payments        |    103886
-- raw_orders                |     99441
-- raw_customers             |     99441
-- raw_order_reviews         |     99224
-- raw_products              |     32951
-- raw_sellers               |      3095
-- raw_category_translation  |        71

-- 2. Checking for missing values in orders (empty text counts as missing)

SELECT COUNT(*) AS total_orders,
  COUNT(*) FILTER (WHERE order_approved_at IS NULL OR order_approved_at = '') AS missing_approved,
  COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL OR order_delivered_carrier_date = '') AS missing_carrier_date,
  COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL OR order_delivered_customer_date = '') AS missing_customer_date,
  COUNT(*) FILTER (WHERE order_estimated_delivery_date IS NULL OR order_estimated_delivery_date = '') AS missing_estimated_delivery_date
FROM raw_orders;

-- Results: 
-- total_orders | missing_approved | missing_carrier_date | missing_customer_date | missing_estimated_delivery
--   99441      |              160 |                 1783 |                  2965 |                          0

-- 3. Order status distribution check.

SELECT order_status, COUNT(*) AS orders,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM raw_orders 
GROUP BY order_status 
ORDER BY orders DESC;

-- Results: 
-- order_status | orders |   pct
-- delivered    |  96478 | 97.02
-- shipped      |   1107 |  1.11
-- canceled     |    625 |  0.63
-- unavailable  |    609 |  0.61
-- invoiced     |    314 |  0.32
-- processing   |    301 |  0.30
-- created      |      5 |  0.01
-- approved     |      2 |  0.00

-- 4. Checking first and last order dates.

SELECT MIN(order_purchase_timestamp) AS first_order, MAX(order_purchase_timestamp) AS last_order
FROM raw_orders;

--Results: 
-- first_order         |      last_order
-- 2016-09-04 21:15:19 | 2018-10-17 17:30:18

-- 5. Delivered orders with no delivery date

SELECT COUNT(*) AS delivered_without_date 
FROM raw_orders
WHERE order_status = 'delivered'
  AND (order_delivered_customer_date IS NULL OR order_delivered_customer_date = '');

--Results: 
-- delivered_without_date = 8

-- 6. Duplicate checks

SELECT 'orders' AS check_name, COUNT(*) AS total_rows, COUNT(DISTINCT order_id) AS distinct_keys FROM raw_orders
UNION ALL SELECT 'reviews by order_id', COUNT(*), COUNT(DISTINCT order_id) FROM raw_order_reviews
UNION ALL SELECT 'customers (customer_id vs unique id)', COUNT(DISTINCT customer_id), COUNT(DISTINCT customer_unique_id) FROM raw_customers
UNION ALL SELECT 'geolocation by zip prefix', COUNT(*), COUNT(DISTINCT geolocation_zip_code_prefix) FROM raw_geolocation;

--Results:
-- check_name                             | total_rows | distinct_keys
-- reviews by order_id                    |      99224 |         98673
-- orders                                 |      99441 |         99441
-- customers (customer_id vs unique id)   |      99441 |         96096
-- geolocation by zip prefix              |    1000163 |         19015

-- 7. Orders per month (is the time span evenly covered?)

SELECT LEFT(order_purchase_timestamp, 7) AS month, COUNT(*) AS orders
FROM raw_orders GROUP BY 1 ORDER BY 1;

--Results: 
-- month   | orders
-- 2016-09 |      4
-- 2016-10 |    324
-- 2016-12 |      1
-- 2017-01 |    800
-- 2017-02 |   1780
-- 2017-03 |   2682
-- 2017-04 |   2404
-- 2017-05 |   3700
-- 2017-06 |   3245
-- 2017-07 |   4026
-- 2017-08 |   4331
-- 2017-09 |   4285
-- 2017-10 |   4631
-- 2017-11 |   7544
-- 2017-12 |   5673
-- 2018-01 |   7269
-- 2018-02 |   6728
-- 2018-03 |   7211
-- 2018-04 |   6939
-- 2018-05 |   6873
-- 2018-06 |   6167
-- 2018-07 |   6292
-- 2018-08 |   6512
-- 2018-09 |     16
-- 2018-10 |      4