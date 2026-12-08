-- ======================================================================
-- Fulfilment Stages & Average Fulfilment Time by Customer / Seller State
-- ======================================================================

-- 1. Reconciliation check

SELECT COUNT(*) AS valid_orders,
  ROUND(MAX(ABS(delivery_days - (approval_hours/24.0 + handover_days + transit_days)))::numeric, 4) AS max_gap_days
FROM orders_enriched WHERE stage_valid;
-- Results: valid_orders = 93599, max_gap_days = 0.0000
-- Findings: As we subtracted delivery days with sum of all stages and got 0 as results all stages lineup cleanly with delivery days

-- 2. Overall baseline

SELECT COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days))::numeric,1) AS median_delivery_days,
  ROUND((AVG(approval_hours) FILTER (WHERE stage_valid))::numeric,1) AS avg_approval_hours,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_transit_days
FROM orders_enriched;
--Results: Overall Baseline Summary (orders_enriched):
-- orders: 94,931
-- avg_delivery_days: 12.6 | median_delivery_days: 10.2
-- avg_approval_hours: 9.6 | avg_handover_days: 2.8 | avg_transit_days: 9.4
-- Findings: 1. Mean (12.6) is above the median (10.2): a tail of very slow orders pulls the average up.
--           2. Carrier transit is the longest stage (9.4 of 12.6 days, about three quarters), handover is next (2.8 days), and approval is minor (under half a day).

--3. Where does time go

WITH s AS (
  SELECT AVG(approval_hours/24.0) AS approval_d, AVG(handover_days) AS handover_d, AVG(transit_days) AS transit_d
  FROM orders_enriched WHERE stage_valid)
SELECT ROUND(approval_d::numeric,2) AS approval_days, ROUND(handover_d::numeric,2) AS handover_days,
  ROUND(transit_d::numeric,2) AS transit_days,
  ROUND((100*approval_d/(approval_d+handover_d+transit_d))::numeric,1) AS approval_pct,
  ROUND((100*handover_d/(approval_d+handover_d+transit_d))::numeric,1) AS handover_pct,
  ROUND((100*transit_d/(approval_d+handover_d+transit_d))::numeric,1) AS transit_pct
FROM s;
-- Results: Stage Share Breakdown (sequence-valid orders):
-- approval_days: 0.40 (3.2%) | handover_days: 2.84 (22.4%) | transit_days: 9.40 (74.4%)
-- Findings: Carrier transit is about three quarters of the total journey (74.4%), handover to the carrier
-- is about a fifth (22.4%), and approval is negligible (3.2%). If delays cluster in particular regions,
-- transit is the first stage to check, and the handover stage is the secondary lever.

-- =========================================
-- Follow up queries for customer state view
-- =========================================

-- A. Promise vs reality: are remote states given longer estimates?
SELECT customer_state, COUNT(*) AS orders,
  ROUND(AVG(EXTRACT(EPOCH FROM (estimated_ts - purchase_ts))/86400.0)::numeric,1) AS avg_promised_days,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_actual_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY customer_state HAVING COUNT(*) >= 100
ORDER BY avg_actual_days DESC;
-- Findings: Promised delivery time varies a lot by state (SP 19.0 days, AM 45.3, RO 38.7).
-- The cushion (promised minus actual) is smallest in the highest-delay states (AL 7.9 days, 24.11% late, 
-- MA 8.7 days, 19.80%) and largest in AM (18.9 days, 4.14%) and RO (19.3 days, 2.90%).
-- Delay rate therefore reflects how tight the estimate is, not only how slow the delivery is.
-- This is consistent with, but does not prove, estimate-setting as the driver; the data does not say how estimates were set.

-- B. Rate vs volume: where do most late orders come from?
SELECT customer_state, COUNT(*) AS orders,
  COUNT(*) FILTER (WHERE is_delayed) AS delayed_orders,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY customer_state ORDER BY delayed_orders DESC LIMIT 10;
-- Findings: SP (2,379) and RJ (1,658) together produce about half of all late orders.
-- RJ has 13.64% delay rate (vs SP 5.97%) on 12,154 orders, so it is the largest fixable pool by volume.
-- Small states with high rates (CE 15.53%, BA 14.21%) add few late orders in total.
-- Priority by volume (SP, RJ, MG, BA) differs from priority by rate (CE, BA, AL, MA).

-- B2. Share of all late orders vs share of all orders
SELECT customer_state,
  COUNT(*) FILTER (WHERE is_delayed) AS delayed_orders,
  ROUND(100.0*COUNT(*) FILTER (WHERE is_delayed)/SUM(COUNT(*) FILTER (WHERE is_delayed)) OVER (),1) AS pct_of_all_delays,
  ROUND(100.0*COUNT(*)/SUM(COUNT(*)) OVER (),1) AS pct_of_all_orders
FROM orders_enriched GROUP BY customer_state ORDER BY delayed_orders DESC LIMIT 10;
-- Findings: SP (30.5% of late orders) and RJ (21.2%) together produce 51.7% of all late orders.
-- SP is 42.0% of orders but only 30.5% of delays (below-average lateness); RJ is 12.8% of orders but
-- 21.2% of delays (the only large over-represented state).
-- BA (3.4% of orders, 5.9% of delays), CE (1.3% vs 2.5%) and ES (2.1% vs 3.1%) are over-represented but small.
-- Rough what-if: bringing RJ's delay rate (13.64%) down to SP's (5.97%) would remove about 930 late orders,
-- around 12% of all late orders.

-- C. Spread: is the tail the difference?
SELECT customer_state, COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_days,
  ROUND(STDDEV(delivery_days)::numeric,1) AS stddev_days,
  ROUND((PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY delivery_days))::numeric,1) AS p90_days,
  ROUND(AVG(EXTRACT(EPOCH FROM (estimated_ts - purchase_ts))/86400.0)::numeric,1) AS avg_promised_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY customer_state HAVING COUNT(*) >= 100
ORDER BY delay_pct DESC;
-- Findings: The cushion alone does not explain delay rates: RJ (10.9 days) and SP (10.2) have similar cushions
-- but RJ is late 13.64% vs 5.97%. The difference is spread: std dev 11.6 days in RJ vs 6.7 in SP,
-- and RJ's P90 (29.1 days) exceeds its average promise (26.3) while SP's P90 (15.8) is well inside its (19.0).
-- Cushion divided by std dev tracks delay rate: below about 1.0 (SE, AL, MA, BA, RJ) states are late 11-24%;
-- above about 1.4 (SP, MG, PR) they are late 5-7%.
-- Caveat: P90 vs promise is partly circular; correlation across 23 states is consistent with, not proof of, a cause.

-- D. Safety margin: cushion in standard deviations vs delay rate

WITH s AS (
  SELECT customer_state, COUNT(*) AS orders,
    AVG(EXTRACT(EPOCH FROM (estimated_ts - purchase_ts))/86400.0) AS promised,
    AVG(delivery_days) AS actual,
    STDDEV(delivery_days) AS sd,
    100.0*AVG(is_delayed::int) AS delay_pct
  FROM orders_enriched GROUP BY customer_state HAVING COUNT(*) >= 100)
SELECT customer_state, orders,
  ROUND((promised-actual)::numeric,1) AS cushion_days,
  ROUND(sd::numeric,1) AS sd_days,
  ROUND(((promised-actual)/sd)::numeric,2) AS cushion_in_sd,
  ROUND(delay_pct::numeric,2) AS delay_pct,
  ROUND((CORR((promised-actual)/sd, delay_pct) OVER ())::numeric,2) AS corr_all
FROM s ORDER BY cushion_in_sd;
-- Findings: Across the 24 states, delay rate correlates -0.83 with the cushion measured in standard deviations
-- (promised minus actual days, divided by std dev of delivery days).
-- Below about 1.0 (SE, AL, PI, CE, MA, BA, ES, RJ, RN) states are late 11-24% of the time;
-- above about 1.4 (RS, SP, MT, DF, MG, PR) they are late 5-7%. TO (13.11%, 267 orders) is a small-sample exception.
-- Caveat: this ratio is a z-score of the promised date, so a strong correlation is partly expected.
-- It summarises two levers (average margin and consistency) in one number; it is not proof of a cause.

-- E. Finding number states removed

SELECT (SELECT COUNT(*) FROM orders_enriched) AS all_orders,
  (SELECT SUM(orders) FROM v_fulfilment_by_customer_state) AS orders_in_view;
-- Results: all_orders = 94931, orders_in_view = 94744
--          187 orders (0.20%) are in states with fewer than 100 orders and are not in the view.

-- F. State names and orders counts that has fewer than 100 orders

SELECT customer_state, COUNT(*) AS orders
FROM orders_enriched
GROUP BY customer_state
HAVING COUNT(*) < 100
ORDER BY orders DESC;
-- Results: AC = 80, AP = 67, RR = 40

-- =========================================
-- Follow up queries for seller state view
-- =========================================

-- A. How much is left out by the 100-order minimum?

SELECT (SELECT COUNT(*) FROM orders_enriched) AS all_orders,
  (SELECT SUM(orders) FROM v_fulfilment_by_seller_state) AS orders_in_view;
-- Results: all_orders: 94931, orders_in_view: 94682

-- B. Which seller states were dropped?

SELECT seller_state, COUNT(*) AS orders
FROM orders_enriched
GROUP BY seller_state
HAVING COUNT(*) < 100
ORDER BY orders DESC;
-- Results: CE: 84, RN: 49, MS: 43, PB: 32, RO: 13, PI: 10, PA: 8, SE: 7, AM: 3

-- 4. Same state vs cross state

SELECT (seller_state = customer_state) AS same_state, COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY 1;
-- Results: same_state = TRUE: 34,149 orders, 7.9 days avg, 6.14% late
--          same_state = FALSE: 60,782 orders, 15.2 days avg, 9.39% late
-- Findings: 64% of orders cross a state border. They take about twice as long (15.2 vs 7.9 days) and are late
-- 1.5 times as often (9.39% vs 6.14%), producing about 73% of late orders from 64% of orders.
-- Caveat: same-state orders are probably mostly SP to SP, so this may reflect SP rather than distance in general (see query 5).

-- 5. Same vs cross state, separating SP-origin from other origins

SELECT (seller_state = 'SP') AS sp_origin,
  (seller_state = customer_state) AS same_state,
  COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY 1,2 ORDER BY 1,2;
-- Results: non-SP cross-state 23,690 orders, 13.9 days, 6.88% | non-SP same-state 3,895, 7.9 days, 4.90%
--          SP cross-state 37,092, 16.0 days, 10.99%           | SP same-state 30,254, 7.9 days, 6.30%
-- Findings: Same-state orders take 7.9 days for SP and non-SP sellers alike, so the same-vs-cross gap is a real distance effect.
-- SP-origin orders are later within both groups, even though SP sellers have a lower cross-state share (55% vs 86%),
-- so same-vs-cross mix does not explain SP's higher delay rate. Destination mix within cross-state is untested (route analysis, Day 6).
-- SP seller to another state is 39% of orders but about 52% of all late orders: the largest single pool.


