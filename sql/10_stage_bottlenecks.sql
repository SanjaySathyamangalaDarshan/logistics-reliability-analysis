-- =================================================
-- Fulfilment stage breakdown: on-time vs. delayed
-- =================================================

-- 1. Stage times for late vs on-time orders, split by same-state vs cross-state
SELECT (seller_state = customer_state) AS same_state, is_delayed, COUNT(*) AS orders,
  ROUND(AVG(approval_hours/24.0)::numeric,2) AS approval_days,
  ROUND(AVG(handover_days)::numeric,2) AS handover_days,
  ROUND(AVG(transit_days)::numeric,2) AS transit_days,
  ROUND(AVG(delivery_days)::numeric,2) AS total_days
FROM orders_enriched WHERE stage_valid
GROUP BY 1,2 ORDER BY 1,2;
-- Results (stage_valid orders): cross-state on time 54,258 orders: 0.41 / 2.65 / 10.07 days (approval / handover / transit), total 13.13;
-- cross-state late 5,682: 0.49 / 4.98 / 30.13, total 35.61; same-state on time 31,571: 0.37 / 2.54 / 4.25, total 7.16;
-- same-state late 2,088: 0.54 / 6.28 / 13.63, total 20.44.

-- 2. How much of the extra time of late orders is each stage?
WITH s AS (
  SELECT (seller_state = customer_state) AS same_state, is_delayed,
    AVG(approval_hours/24.0) AS a, AVG(handover_days) AS h, AVG(transit_days) AS t
  FROM orders_enriched WHERE stage_valid GROUP BY 1,2)
SELECT l.same_state,
  ROUND((l.a - o.a)::numeric,2) AS approval_extra_days,
  ROUND((l.h - o.h)::numeric,2) AS handover_extra_days,
  ROUND((l.t - o.t)::numeric,2) AS transit_extra_days,
  ROUND((100*(l.t - o.t)/((l.a - o.a)+(l.h - o.h)+(l.t - o.t)))::numeric,1) AS transit_share_pct
FROM s l JOIN s o ON l.same_state = o.same_state AND l.is_delayed AND NOT o.is_delayed;
-- Results: extra days of late vs on-time orders: cross-state approval 0.08, handover 2.34, transit 20.06 (transit 89.2% of the extra time);
-- same-state approval 0.17, handover 3.73, transit 9.38 (transit 70.6%).
-- Findings for both A & B: Transit is the stage that separates late from on-time orders in both groups. Its share of the extra time (89.2% / 70.6%)
-- is higher than its share of an on-time order (76.7% / 59.4%); handover is lower (10.4% / 28.1% vs 20.2% / 35.5%).
-- Handover is a meaningful secondary part of lateness for same-state orders (3.7 extra days, 28%). Approval is negligible.
-- Caveat: late orders are slow by definition, so raw durations differ by construction; the comparison of shares is the informative part.
-- Olist has no carrier ID, so transit cannot be split between carrier performance and route geography.

-- Creating a route stages bottleneck view

CREATE OR REPLACE VIEW v_stage_bottleneck_route AS
WITH base AS (
  SELECT (seller_state = customer_state) AS same_state,
    AVG(approval_hours/24.0) AS a0, AVG(handover_days) AS h0, AVG(transit_days) AS t0
  FROM orders_enriched WHERE stage_valid GROUP BY 1),
r AS (
  SELECT route, seller_state, customer_state, (seller_state = customer_state) AS same_state,
    COUNT(*) AS orders,
    AVG(approval_hours/24.0) AS a, AVG(handover_days) AS h, AVG(transit_days) AS t
  FROM orders_enriched WHERE stage_valid
  GROUP BY 1,2,3,4 HAVING COUNT(*) >= 100)
SELECT r.route, r.seller_state, r.customer_state, r.orders,
  ROUND(r.a::numeric,2) AS approval_days,
  ROUND(r.h::numeric,2) AS handover_days,
  ROUND(r.t::numeric,2) AS transit_days,
  ROUND((r.a - b.a0)::numeric,2) AS approval_excess_days,
  ROUND((r.h - b.h0)::numeric,2) AS handover_excess_days,
  ROUND((r.t - b.t0)::numeric,2) AS transit_excess_days,
  CASE WHEN GREATEST(r.t-b.t0, r.h-b.h0, r.a-b.a0) < 0.5 THEN 'none'
       WHEN (r.t-b.t0) >= (r.h-b.h0) AND (r.t-b.t0) >= (r.a-b.a0) THEN 'transit'
       WHEN (r.h-b.h0) >= (r.a-b.a0) THEN 'handover'
       ELSE 'approval' END AS bottleneck_stage,
  ROUND((r.orders * GREATEST(r.t-b.t0, r.h-b.h0, r.a-b.a0, 0))::numeric,0) AS bottleneck_score_order_days
FROM r JOIN base b USING (same_state);

SELECT * FROM v_stage_bottleneck_route ORDER BY bottleneck_score_order_days DESC LIMIT 10;
SELECT bottleneck_stage, COUNT(*) AS routes, SUM(orders) AS orders
FROM v_stage_bottleneck_route GROUP BY 1 ORDER BY 2 DESC;

-- Follow up queries for route stage bottleneck view

-- A. Summary weighted by score, not by order count
SELECT bottleneck_stage, COUNT(*) AS routes, SUM(orders) AS orders,
  SUM(bottleneck_score_order_days) AS score_order_days,
  ROUND(100.0*SUM(bottleneck_score_order_days)/SUM(SUM(bottleneck_score_order_days)) OVER (),1) AS pct_of_score
FROM v_stage_bottleneck_route
WHERE bottleneck_stage <> 'none'
GROUP BY 1 ORDER BY 4 DESC;

-- B. Which routes have a real handover problem?
SELECT route, orders, handover_days, handover_excess_days
FROM v_stage_bottleneck_route
WHERE bottleneck_stage = 'handover'
ORDER BY handover_excess_days DESC;
-- Summary (0.5-day materiality threshold): transit 32 routes, 29,530 orders, 64,174 order-days (99.3% of score);
-- handover 3 routes, 413 orders, 478 order-days (0.7%); no approval bottlenecks; 34 routes (58,510 orders) have none.
-- Without the threshold, handover appeared as the bottleneck on 14 routes and 43,885 orders, an artefact of picking the largest of three tiny excesses.
-- Handover routes: MA > SP (117 orders, 5.22 days, +2.35), RS > PR (+0.72), MG > ES (+0.66). MA > SP matches the MA seller finding (Day 5).
-- Findings: Route-level bottlenecks are almost entirely carrier transit. Seller handover is a real problem only for MA sellers.
-- Caveat: baseline is the cross-state average, which does not control for distance (see distance-adjusted view).

-- Building an order level distance view

CREATE OR REPLACE VIEW v_order_distance AS
SELECT o.order_id,
  2*6371*ASIN(SQRT(
    POWER(SIN(RADIANS(c.lat::float8 - s.lat::float8)/2),2) +
    COS(RADIANS(s.lat::float8))*COS(RADIANS(c.lat::float8))*
    POWER(SIN(RADIANS(c.lng::float8 - s.lng::float8)/2),2))) AS distance_km
FROM orders_enriched o
JOIN clean_geolocation s ON s.zip_prefix = o.seller_zip
JOIN clean_geolocation c ON c.zip_prefix = o.customer_zip;

-- A. Coverage: how many orders got a distance?
SELECT (SELECT COUNT(*) FROM v_order_distance) AS with_distance,
  (SELECT COUNT(*) FROM orders_enriched) AS all_orders;

-- B. How much does distance explain

SELECT ROUND(CORR(d.distance_km, e.transit_days)::numeric,2) AS corr,
  ROUND(REGR_R2(e.transit_days, d.distance_km)::numeric,2) AS r2
FROM orders_enriched e JOIN v_order_distance d USING (order_id) WHERE e.stage_valid;

-- Distance-adjusted route view

CREATE OR REPLACE VIEW v_stage_bottleneck_route_dist AS
WITH o AS (
  SELECT e.route, e.seller_state, e.customer_state, e.transit_days, e.handover_days, d.distance_km,
    CASE WHEN d.distance_km < 100  THEN '1: <100 km'
         WHEN d.distance_km < 500  THEN '2: 100-500 km'
         WHEN d.distance_km < 1000 THEN '3: 500-1000 km'
         WHEN d.distance_km < 1500 THEN '4: 1000-1500 km'
         WHEN d.distance_km < 2500 THEN '5: 1500-2500 km'
         ELSE '6: 2500+ km' END AS band
  FROM orders_enriched e JOIN v_order_distance d USING (order_id)
  WHERE e.stage_valid),
b AS (SELECT band, AVG(transit_days) AS t_band, AVG(handover_days) AS h_band FROM o GROUP BY band)
SELECT o.route, o.seller_state, o.customer_state, COUNT(*) AS orders,
  ROUND(AVG(o.distance_km)::numeric,0) AS avg_km,
  ROUND(AVG(o.transit_days)::numeric,2) AS transit_days,
  ROUND(AVG(o.transit_days - b.t_band)::numeric,2) AS transit_excess_vs_distance_days,
  ROUND(AVG(o.handover_days - b.h_band)::numeric,2) AS handover_excess_days,
  ROUND((COUNT(*)*AVG(o.transit_days - b.t_band))::numeric,0) AS transit_excess_order_days
FROM o JOIN b USING (band)
GROUP BY o.route, o.seller_state, o.customer_state
HAVING COUNT(*) >= 100;

SELECT * FROM v_stage_bottleneck_route_dist ORDER BY transit_excess_order_days DESC LIMIT 10;
-- Coverage: 94,461 of 94,931 orders (99.5%) have a straight-line distance between zip-prefix centres (haversine, not road distance).
-- Distance vs transit time: corr 0.42, r2 0.18 (stage_valid orders): distance explains about 18% of transit variation.
-- Distance-adjusted top 10 (transit excess vs orders in the same distance band, order-days): SP > RJ 29,571 (+3.74 days), SP > SC 5,830,
-- SP > RS 4,721, SP > BA 4,678, MG > RJ 2,609, SP > GO 2,512, PR > RJ 2,162, SP > PA 1,872, SP > ES 1,719, SP > AL 1,196.
-- Findings: SP > RJ is the largest transit bottleneck once distance is controlled. Three RJ-bound routes (from SP, MG, PR) are in the top 10,
-- consistent with a transit problem on deliveries into RJ rather than a single-origin problem.
-- Far northern routes (CE, MA, PE) drop out of the top 10, so their earlier scores were partly distance.
-- Caveat: the 6 distance bands are broad and distance explains only 18% of transit variation, so this is a rough adjustment.

-- 3. Transit days in spike vs normal months, by customer state

SELECT customer_state,
  COUNT(*) FILTER (WHERE spike) AS spike_orders,
  ROUND((AVG(transit_days) FILTER (WHERE NOT spike))::numeric,1) AS transit_normal,
  ROUND((AVG(transit_days) FILTER (WHERE spike))::numeric,1) AS transit_spike,
  ROUND((AVG(transit_days) FILTER (WHERE spike) - AVG(transit_days) FILTER (WHERE NOT spike))::numeric,1) AS transit_increase
FROM (SELECT *, (DATE_TRUNC('month', purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike
      FROM orders_enriched WHERE stage_valid) x
GROUP BY customer_state
HAVING COUNT(*) FILTER (WHERE spike) >= 50 AND COUNT(*) FILTER (WHERE NOT spike) >= 100
ORDER BY transit_increase DESC;
-- Findings: In the spike months transit rose in 21 of 22 states (SP +2.0, most +3 to +6, PA +9.0, MA +8.4, RJ +8.4, CE +8.2); AL did not change
-- (20.9 days both periods, 80 spike orders), so AL's high delay rate is steady, not spike-driven. RJ has 2,722 spike orders (10.2 to 18.7 days).

-- 4. The same by origin type 

SELECT (seller_state='SP') AS sp_origin, (seller_state = customer_state) AS same_state,
  ROUND((AVG(transit_days) FILTER (WHERE NOT spike))::numeric,1) AS transit_normal,
  ROUND((AVG(transit_days) FILTER (WHERE spike))::numeric,1) AS transit_spike,
  ROUND((AVG(transit_days) FILTER (WHERE spike) - AVG(transit_days) FILTER (WHERE NOT spike))::numeric,1) AS transit_increase
FROM (SELECT *, (DATE_TRUNC('month', purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike
      FROM orders_enriched WHERE stage_valid) x
GROUP BY 1,2 ORDER BY 1,2;
-- Findings: Same-state transit barely changed (+0.4 non-SP, +1.7 SP). Cross-state rose +3.2 days for other origins and +6.1 for SP-origin orders;
-- the Day 6 destination-weighted gap (2.12 days) is smaller because this raw comparison includes destination mix.

-- 5. Delay rate and share by flag

SELECT stage_valid, COUNT(*) AS orders, ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct
FROM orders_enriched GROUP BY 1;
-- Findings: flagged orders (1,332) are late 2.55% of the time vs 8.30% for valid orders (93,599). Including them would lower the stage-analysis delay rate
-- from 8.30% to 8.22%; no material bias.

-- 6. Share of flagged orders by month

SELECT DATE_TRUNC('month', purchase_ts)::date AS month, COUNT(*) AS orders,
  ROUND(100.0*COUNT(*) FILTER (WHERE NOT stage_valid)/COUNT(*),2) AS pct_flagged
FROM orders_enriched GROUP BY 1 ORDER BY 1;
-- Findings: flagged share is under 2.1% in most months but 5.56% in Apr 2018 and 9.16% in Jul 2018, which hold about 70% of all flagged orders
-- (likely timestamp logging issues in those months).

-- Creating monthly stage view

CREATE OR REPLACE VIEW v_monthly_stage AS
SELECT DATE_TRUNC('month', purchase_ts)::date AS month,
  COUNT(*) FILTER (WHERE stage_valid) AS valid_orders,
  ROUND((AVG(approval_hours/24.0) FILTER (WHERE stage_valid))::numeric,2) AS approval_days,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,2) AS handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,2) AS transit_days
FROM orders_enriched GROUP BY 1;

