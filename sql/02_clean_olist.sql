-- 1. This shows how many orders get removed as new filter applied

SELECT COUNT(*) AS all_orders,
  COUNT(*) FILTER (WHERE order_status = 'delivered') AS delivered,
  COUNT(*) FILTER (WHERE order_status = 'delivered'
    AND NULLIF(order_delivered_customer_date,'') IS NOT NULL) AS delivered_with_date,
  COUNT(*) FILTER (WHERE order_status = 'delivered'
    AND NULLIF(order_delivered_customer_date,'') IS NOT NULL
    AND order_purchase_timestamp::timestamp >= '2017-01-01'
    AND order_purchase_timestamp::timestamp <  '2018-09-01') AS in_window
FROM raw_orders;

-- Results: 
-- all_orders | delivered | delivered with date | in window
-- 99441      | 96478     | 96470               | 96203

-- 2. Creating Clean Orders Table.

CREATE TABLE clean_orders AS
WITH base AS (
  SELECT order_id, customer_id,
    order_purchase_timestamp::timestamp AS purchase_ts,
    NULLIF(order_approved_at,'')::timestamp AS approved_ts,
    NULLIF(order_delivered_carrier_date,'')::timestamp AS carrier_ts,
    order_delivered_customer_date::timestamp AS delivered_ts,
    order_estimated_delivery_date::timestamp AS estimated_ts
  FROM raw_orders
  WHERE order_status = 'delivered'
    AND NULLIF(order_delivered_customer_date,'') IS NOT NULL
    AND order_purchase_timestamp::timestamp >= '2017-01-01'
    AND order_purchase_timestamp::timestamp <  '2018-09-01'
)
SELECT *,
  EXTRACT(EPOCH FROM (delivered_ts - purchase_ts))/86400.0 AS delivery_days,
  EXTRACT(EPOCH FROM (delivered_ts - estimated_ts))/86400.0 AS delay_days,
  (delivered_ts > estimated_ts) AS is_delayed,
  EXTRACT(EPOCH FROM (approved_ts - purchase_ts))/3600.0 AS approval_hours,
  EXTRACT(EPOCH FROM (carrier_ts - approved_ts))/86400.0 AS handover_days,
  EXTRACT(EPOCH FROM (delivered_ts - carrier_ts))/86400.0 AS transit_days
FROM base;

-- Points to note : Epoch takes gap between two timestamp in seconds and dividing by 86400 (number of seconds in a day) gives us days and dividing by 3600 gives us hours
-- 1. delivery_days = delivered minus purchase: total time the customer waited
-- 2. delay_days = delivered minus estimated: positive means late, negative means early
-- 3. is_delayed = true when delivered is later than estimated
-- 4. approval_hours = purchase to approval (stage 1, in hours)
-- 5. handover_days = approval to carrier pickup (stage 2, seller handling)
-- 6.transit_days = carrier pickup to customer (stage 3, shipping)

-- 3. Sanity check for clean orders table

SELECT COUNT(*) AS rows_total,
  COUNT(*) FILTER (WHERE approved_ts IS NULL) AS no_approval,
  COUNT(*) FILTER (WHERE carrier_ts IS NULL) AS no_carrier,
  COUNT(*) FILTER (WHERE carrier_ts < approved_ts) AS carrier_before_approval,
  COUNT(*) FILTER (WHERE delivered_ts < carrier_ts) AS delivered_before_carrier,
  ROUND(100.0 * AVG(is_delayed::int), 2) AS delay_pct,
  ROUND(AVG(delivery_days)::numeric, 1) AS avg_delivery_days
FROM clean_orders;

-- Results: 
-- rows_total  |  no_approval  |  no_carrier  |  carrier_before_approval  |  delivered_before_carrier  |  delay_pct  |  avg_delivery_days
-- 96203       |  14           |  1           |  1350                     |  19                        |  8.13       |  12.5
-- Findings : As we see here there are 1350 orders that were picked up by carrier before approval and 19 orders showing delivered before carrier pickup

-- 4. Altering clean orders table by adding new stage valid column

ALTER TABLE clean_orders ADD COLUMN stage_valid BOOLEAN;
UPDATE clean_orders
SET stage_valid = (approved_ts IS NOT NULL AND carrier_ts IS NOT NULL
  AND purchase_ts <= approved_ts AND approved_ts <= carrier_ts
  AND carrier_ts <= delivered_ts);

SELECT stage_valid, COUNT(*) AS orders,
  ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct
FROM clean_orders GROUP BY stage_valid;

-- Results:
-- stage_valid  |  orders  |  pct
-- FALSE        |  1384    |  1.44
-- TRUE         |  94819   |  98.56
-- Findings: 1384 orders (1.44%) have stage_valid = FALSE and rest are valid. The 1384 break down as 1350 carrier-before-approval,
--           19 delivered-before-carrier, 14 with no approval date and 1 with no carrier date.

-- 5. Sanity check for 1350 carrier before approval orders

SELECT COUNT(*) AS orders,
  ROUND(MIN(handover_days)::numeric, 2) AS worst_gap_days,
  ROUND(AVG(handover_days)::numeric, 2) AS avg_gap_days,
  COUNT(*) FILTER (WHERE handover_days > -1) AS within_one_day
FROM clean_orders WHERE carrier_ts < approved_ts;

-- Results: 897 of the 1,350 (66%) are within one day. That looks like logging lag or time-zone mismatch, not a real problem. 453 orders (34%) are more than a day out of sequence. The worst gap is -171 days, which can only be a data error, and it drags the average down to -1.03 days.
-- Findings: So flagging is right call. Stage analysis should use only stage_valid = True, and we will keep all 1384 rows for delay-rate analysis, because that uses onlt purchases, delivered and estimated dates.

-- 6. Creating clean review table

CREATE TABLE clean_reviews AS
SELECT DISTINCT ON (order_id) order_id,
  review_score::int AS review_score,
  review_answer_timestamp::timestamp AS answered_ts
FROM raw_order_reviews
ORDER BY order_id, review_answer_timestamp::timestamp DESC;

-- 7. Creating clean geo location table

CREATE TABLE clean_geolocation AS
SELECT geolocation_zip_code_prefix AS zip_prefix,
  AVG(geolocation_lat::numeric) AS lat,
  AVG(geolocation_lng::numeric) AS lng
FROM raw_geolocation
GROUP BY 1;

-- 8. An order can contain items from several sellers so wrote a query to get a check of this

SELECT COUNT(*) AS orders,
  COUNT(*) FILTER (WHERE sellers > 1) AS multi_seller_orders
FROM (SELECT order_id, COUNT(DISTINCT seller_id) AS sellers
      FROM raw_order_items GROUP BY order_id) t;

-- Results: orders = 98666
--          multi_seller_orders = 1278

-- 9. Creating order enriched table 

CREATE TABLE orders_enriched AS
WITH item_agg AS (
  SELECT order_id, MIN(seller_id) AS seller_id, COUNT(*) AS items,
    SUM(price::numeric) AS item_value, SUM(freight_value::numeric) AS freight_value
  FROM raw_order_items
  GROUP BY order_id
  HAVING COUNT(DISTINCT seller_id) = 1
)
SELECT o.*, c.customer_unique_id, c.customer_state,
  c.customer_zip_code_prefix AS customer_zip,
  s.seller_state, s.seller_zip_code_prefix AS seller_zip,
  s.seller_state || ' > ' || c.customer_state AS route,
  i.items, i.item_value, i.freight_value, r.review_score
FROM clean_orders o
JOIN item_agg i USING (order_id)
JOIN raw_customers c USING (customer_id)
JOIN raw_sellers s ON s.seller_id = i.seller_id
LEFT JOIN clean_reviews r USING (order_id); -- N

-- 10. Adding Indexes for optimising the query

CREATE INDEX idx_oe_order ON orders_enriched(order_id);
CREATE INDEX idx_oe_route ON orders_enriched(route);
CREATE INDEX idx_oe_cstate ON orders_enriched(customer_state);
CREATE INDEX idx_oe_sstate ON orders_enriched(seller_state);
CREATE INDEX idx_oe_purchase ON orders_enriched(purchase_ts);

-- 11. Total row check for tabels

SELECT (SELECT COUNT(*) FROM raw_orders) AS raw_rows,
  (SELECT COUNT(*) FROM clean_orders) AS clean_orders_rows,
  (SELECT COUNT(*) FROM orders_enriched) AS enriched_rows;

-- Results: raw_rows = 99441, clean_orders_rows = 96203, enriched_rows = 94931

-- 12. Three quick checks on order enriched table.

-- 1. One row per order? 

SELECT COUNT(*) AS rows_total, COUNT(DISTINCT order_id) AS distinct_orders
FROM orders_enriched;

-- Results : rows_total = 94931, distinct_orders = 94931
-- FIndings : One row per order: 94,931 rows and 94,931 distinct orders, so no join duplicated anything

-- 2. Did the stage_valid flag carry over?

SELECT stage_valid, COUNT(*) FROM orders_enriched GROUP BY stage_valid;

-- Results: FALSE: 1332, TRUE:93599
-- Findings: 1,332 FALSE plus 93,599 TRUE adds up to 94,931. FALSE dropped from 1,384 to 1,332 because 52 flagged orders were multi-seller and left the table.

-- 3. Did dropping multi-seller orders change the delay rate?

SELECT 'clean_orders' AS tbl, ROUND(100.0 * AVG(is_delayed::int), 2) AS delay_pct FROM clean_orders
UNION ALL
SELECT 'orders_enriched', ROUND(100.0 * AVG(is_delayed::int), 2) FROM orders_enriched;

-- Results: tbl               |     delay_pct
--          orders_enriched   |     8.22
--          clean_orders      |     8.13
-- Findings: Delay rate: 8.22% against 8.13% before, a gap of 0.09 points. Dropping multi-seller orders did not bias the results

