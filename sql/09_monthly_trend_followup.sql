-- ========================================
-- Follow up Queries for monthly trend view
-- ========================================

-- A. Promised vs actual and spread by month

SELECT DATE_TRUNC('month', purchase_ts)::date AS month,
  ROUND(AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0)::numeric,1) AS avg_promised_days,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_actual_days,
  ROUND(STDDEV(delivery_days)::numeric,1) AS sd_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY 1 ORDER BY 1;
-- Findings: Promised days stayed at 22-25 in Nov 2017, Feb 2018 and Mar 2018, but actual days rose to 15-17 (from 11-12)
-- and std dev to 10.8-12.0 (from 7-8), so the cushion fell from about 11 to 5.6-7.5 days (0.49-0.69 std devs).
-- Apr 2018 recovers (cushion 12.0 days, 1.40 std devs, 5.41%). Jun 2018 (1.39%) had generous estimates (27.7 days).
-- Same pattern as across states: delay rate falls as cushion in std devs rises (partly built in, as it is a z-score).
-- Cause of the Feb-Mar 2018 slowdown is not in the data.

-- B. Do the route and SP-origin findings hold outside the three spike months?

SELECT (DATE_TRUNC('month', purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike_month,
  COUNT(*) AS orders,
  ROUND(100.0*AVG(is_delayed::int),2) AS network_delay_pct,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE route='SP > RJ'),2) AS sp_rj_delay_pct,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state='SP' AND customer_state<>'SP'),2) AS sp_cross_delay_pct,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP' AND seller_state<>customer_state),2) AS other_cross_delay_pct
FROM orders_enriched GROUP BY 1;
-- Results: normal months (74,318 orders): network 5.69%, SP > RJ 8.42%, SP-origin cross-state 6.46%, other-origin cross-state 5.03%.
-- Spike months (20,613 orders): network 17.35%, SP > RJ 39.99%, SP-origin cross-state 26.49%, other-origin cross-state 13.55%.
-- Findings: The SP-origin gap exists in both periods but is 1.43 points in normal months vs 12.9 points in spike months;
-- SP > RJ is 8.42% late in normal months (vs 15.66% pooled). Pooled route and SP-origin findings are driven largely by the
-- three spike months. Spike months were identified after seeing the monthly data, so the split is descriptive.

-- C. Censoring check: share of orders still in progress, by purchase month

SELECT LEFT(order_purchase_timestamp,7) AS month, COUNT(*) AS all_orders,
  ROUND(100.0*COUNT(*) FILTER (WHERE order_status IN ('shipped','processing','invoiced','approved','created'))/COUNT(*),1) AS pct_in_progress
FROM raw_orders
WHERE order_purchase_timestamp >= '2017-01-01' AND order_purchase_timestamp < '2018-09-01'
GROUP BY 1 ORDER BY 1;
-- Findings: share of orders still in progress by purchase month is about 1% in Jun-Aug 2018 (0.7-1.2%) and highest in
-- Jan 2017 (4.6%). Status-based censoring is small, so Jun-Aug are not less reliable on that account.
-- Aug 2018 (promised 15.1 days, actual 7.7, 10.56% late) does not fit the cushion pattern; mix shift checked in N.

-- D. Where do the SP-origin excess late orders come from: spike months or the rest?

WITH d AS (
  SELECT (DATE_TRUNC('month',purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike_month,
    customer_state,
    COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
    AVG(is_delayed::int) FILTER (WHERE seller_state='SP') AS sp_rate,
    AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP') AS other_rate
  FROM orders_enriched WHERE seller_state <> customer_state
  GROUP BY 1,2
  HAVING COUNT(*) FILTER (WHERE seller_state='SP') >= 30
     AND COUNT(*) FILTER (WHERE seller_state<>'SP') >= 30)
SELECT spike_month, SUM(sp_orders) AS sp_orders,
  ROUND((100.0*SUM(sp_orders*sp_rate)/SUM(sp_orders))::numeric,2) AS actual_sp_pct,
  ROUND((100.0*SUM(sp_orders*other_rate)/SUM(sp_orders))::numeric,2) AS expected_pct,
  ROUND(SUM(sp_orders*(sp_rate-other_rate))::numeric,0) AS excess_late_orders
FROM d GROUP BY spike_month;
-- Results (cross-state, destination-weighted, at least 30 orders per cell per period):
-- normal months: 28,599 SP orders, 6.47% actual vs 5.73% expected, 210 excess late orders (gap 0.74 points)
-- spike months: 8,037 SP orders, 26.32% actual vs 16.54% expected, 786 excess late orders (gap 9.78 points)
-- Findings: 79% of the SP-origin excess (786 of 996) comes from the three spike months, which hold 22% of SP cross-state orders.
-- Outside the spike months the SP-origin effect is small (0.74 points, about 2.7% of all late orders).
-- The 996 total is below the 1,079 in E3 because D needs 30 orders per cell per period.

-- E. SP > RJ by period

SELECT (DATE_TRUNC('month',purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike_month,
  COUNT(*) AS orders, COUNT(*) FILTER (WHERE is_delayed) AS late_orders,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched WHERE route = 'SP > RJ' GROUP BY 1;
-- Results: SP > RJ normal months 6,188 orders, 521 late, 8.42%; spike months 1,843 orders, 737 late, 39.99%.
-- Findings: The spike months hold 737 of the route's 1,258 late orders (58.6%) from 23% of its orders.

-- F. Order mix by month (does a mix shift explain the drop in promised and actual days in Jul-Aug 2018?)

SELECT DATE_TRUNC('month', purchase_ts)::date AS month,
  COUNT(*) AS orders,
  ROUND(100.0*AVG((seller_state<>customer_state)::int),1) AS pct_cross_state,
  ROUND(100.0*AVG((seller_state='SP')::int),1) AS pct_sp_origin,
  ROUND(100.0*AVG((customer_state IN ('AM','AL','PA','MA','SE','CE','PB','PI','RO','BA','RN'))::int),1) AS pct_north_northeast_dest
FROM orders_enriched GROUP BY 1 ORDER BY 1;
-- Findings: Spike months have a normal order mix (cross-state 63-68%, SP-origin 69-74%, north/north-east about 8.5-9%).
-- The spikes are not a mix shift. Aug 2018 has the lowest cross-state (55.1%) and north/north-east (6.4%) shares,
-- which explains part of its short promised and actual days. Cross-state share drifts down from about 68% to 55-62% over the period.

-- G. Which stage slowed in the spike months? (stage_valid orders only)

SELECT DATE_TRUNC('month', purchase_ts)::date AS month,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,1) AS handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,1) AS transit_days
FROM orders_enriched GROUP BY 1 ORDER BY 1;
-- Findings: Versus Oct 2017 (handover 3.1, transit 8.4), transit rose +2.7 (Nov), +5.0 (Feb), +4.6 (Mar) days while handover
-- changed by +0.5, +0.1, -0.1. The spike-month slowdown is almost entirely carrier transit, not seller handover.
-- Promised days were lengthened in Dec-Jan (27.7, 26.3) while transit stayed high, then shortened in Feb (24.5) as transit peaked.

-- H. SP vs other origins (cross-state, destination-weighted): promised and actual days by period

WITH d AS (
  SELECT (DATE_TRUNC('month',purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike_month,
    customer_state,
    COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
    AVG(delivery_days) FILTER (WHERE seller_state='SP') AS sp_days,
    AVG(delivery_days) FILTER (WHERE seller_state<>'SP') AS other_days,
    AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state='SP') AS sp_prom,
    AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state<>'SP') AS other_prom
  FROM orders_enriched WHERE seller_state <> customer_state
  GROUP BY 1,2
  HAVING COUNT(*) FILTER (WHERE seller_state='SP') >= 30
     AND COUNT(*) FILTER (WHERE seller_state<>'SP') >= 30)
SELECT spike_month,
  ROUND((SUM(sp_orders*sp_days)/SUM(sp_orders) - SUM(sp_orders*other_days)/SUM(sp_orders))::numeric,2) AS days_gap,
  ROUND((SUM(sp_orders*sp_prom)/SUM(sp_orders) - SUM(sp_orders*other_prom)/SUM(sp_orders))::numeric,2) AS promised_gap
FROM d GROUP BY spike_month;
-- Results (cross-state, destination-weighted): normal months days_gap -0.05, promised_gap -1.23; spike months days_gap +2.12, promised_gap -1.47.
-- Findings: In normal months SP-origin orders are as fast as other origins but promised 1.23 days earlier (the whole 0.74-point gap).
-- In spike months they are 2.12 days slower and promised 1.47 days earlier: 59% of the 3.59-day cushion gap is slower delivery, 41% the promise.