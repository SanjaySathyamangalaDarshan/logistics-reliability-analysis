-- =================================================
-- Writing follow up queries for route analysis view
-- =================================================

-- A. Coverage: how many routes and how many orders are in the view?

SELECT COUNT(*) AS routes, SUM(orders) AS orders_in_view,
  (SELECT COUNT(*) FROM orders_enriched) AS all_orders,
  ROUND(100.0*SUM(orders)/(SELECT COUNT(*) FROM orders_enriched),1) AS coverage_pct
FROM v_route_performance;
-- Results: routes = 70, orders_in_view = 89,822, all_orders = 94,931, coverage = 94.6%
-- Findings: 70 routes have 100+ orders and cover 94.6% of orders. The remaining 5.4% (5,109 orders) sit in
-- routes with fewer than 100 orders each. pct_of_all_delays uses all late orders as the denominator, so route shares
-- are shares of the whole network, not only of the 70 routes.

-- A1. The long tail: routes under the 100-order minimum

SELECT COUNT(*) AS all_routes,
  COUNT(*) FILTER (WHERE orders >= 100) AS routes_in_view,
  COUNT(*) FILTER (WHERE orders < 100) AS small_routes,
  SUM(orders) FILTER (WHERE orders < 100) AS orders_in_small_routes
FROM (SELECT route, COUNT(*) AS orders FROM orders_enriched GROUP BY route) r;

-- A2. How many late orders sit outside the view?

SELECT ROUND(100.0*COUNT(*) FILTER (WHERE is_delayed
    AND route NOT IN (SELECT route FROM v_route_performance))
  / COUNT(*) FILTER (WHERE is_delayed),1) AS pct_of_late_orders_in_small_routes
FROM orders_enriched;
-- A1 results: all_routes = 408, routes_in_view = 70, small_routes = 338, orders_in_small_routes = 5,109
-- A2 results: 5.9% of late orders sit in routes outside the view (5.4% of orders).
-- Findings: 338 of 408 routes (83%) have fewer than 100 orders and hold 5.4% of orders and 5.9% of late orders.
-- Their delay rate is slightly above the network rate, but the difference is small and each route is too thin to rank.
-- They are reported as one "other routes" group instead of being ranked.

-- B. Top 10 routes by number of late orders

SELECT * FROM v_route_performance ORDER BY late_volume_rank LIMIT 10;
-- B findings: The top 10 routes by late volume hold about two thirds of all late orders. SP > SP is the largest route
-- (32% of orders, 24% of late orders) but is below the network delay rate (6.30% vs 8.22%).
-- SP > RJ has 8.5% of orders and about 16% of late orders at a 15.7% delay rate: the single largest problem route.

-- C. Top 10 routes by delay rate

SELECT * FROM v_route_performance ORDER BY delay_rate_rank LIMIT 10;
-- C findings: Eight of the ten highest-rate routes start in SP; most end in the north and north-east. They hold 123 to 483 orders,
-- so their rates are noisy. Only SP > RJ, SP > BA and SP > CE appear in both lists.
-- Destination hint: RJ, BA and CE are late 14-17% regardless of origin (SP or PR); SP > MG and SP > PR are 5-6%.

-- D. Share of all late orders held by the top 5 and top 10 routes by late volume

SELECT SUM(pct_of_all_delays) FILTER (WHERE late_volume_rank <= 5) AS top5_pct,
  SUM(pct_of_all_delays) FILTER (WHERE late_volume_rank <= 10) AS top10_pct
FROM v_route_performance;
-- Results: top 5 routes hold 54.48% of all late orders, top 10 hold 66.17%.
-- Findings: These routes also hold 54.1% and 63.3% of all orders, so late orders are only slightly more concentrated than
-- volume. The top-10 share therefore mostly reflects route size, not unusual lateness. Excess late orders vs the network
-- average is the better priority measure.

-- E. SP vs other origins, same destination

SELECT customer_state,
  COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
  COUNT(*) FILTER (WHERE seller_state<>'SP') AS other_orders,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state='SP'),2) AS sp_delay_pct,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP'),2) AS other_delay_pct,
  ROUND((AVG(delivery_days) FILTER (WHERE seller_state='SP'))::numeric,1) AS sp_days,
  ROUND((AVG(delivery_days) FILTER (WHERE seller_state<>'SP'))::numeric,1) AS other_days
FROM orders_enriched
GROUP BY customer_state
HAVING COUNT(*) FILTER (WHERE seller_state='SP') >= 100
   AND COUNT(*) FILTER (WHERE seller_state<>'SP') >= 100
ORDER BY sp_orders DESC;
-- E findings (provisional): SP-origin orders are later than other origins to the same destination in 16 of 20 non-SP states
-- (e.g. MS 14.65% vs 4.93%, ES 14.28% vs 7.09%, RJ 15.66% vs 9.70%); PE, CE, MT and PB are within 0.4 points.
-- Caveat: "other origins" includes same-state sellers (fast, 4.90% late), so the gap is overstated.
-- Evidence: PR > RJ is late 14.2% (query B), close to SP > RJ at 15.7%, but E shows others to RJ at 9.70%.
-- The SP row compares same-state with cross-state and is excluded. See E2 (cross-state only).

-- E2. Cross-state only: SP vs other origins to the same destination, with promised days

SELECT customer_state,
  COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
  COUNT(*) FILTER (WHERE seller_state<>'SP') AS other_orders,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state='SP'),2) AS sp_delay_pct,
  ROUND(100.0*AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP'),2) AS other_delay_pct,
  ROUND((AVG(delivery_days) FILTER (WHERE seller_state='SP'))::numeric,1) AS sp_days,
  ROUND((AVG(delivery_days) FILTER (WHERE seller_state<>'SP'))::numeric,1) AS other_days,
  ROUND((AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state='SP'))::numeric,1) AS sp_promised,
  ROUND((AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state<>'SP'))::numeric,1) AS other_promised
FROM orders_enriched
WHERE seller_state <> customer_state
GROUP BY customer_state
HAVING COUNT(*) FILTER (WHERE seller_state='SP') >= 100
   AND COUNT(*) FILTER (WHERE seller_state<>'SP') >= 100
ORDER BY sp_orders DESC;
-- Findings: SP-origin orders are later than other origins in 16 of 20 states
-- (exceptions PE, CE, MT, PB), so the E result holds once same-state sellers are excluded.
-- Delivery speed barely differs (SP within about 1 day of other origins; faster in MG and CE).
-- Promised delivery differs: where SP is promised 1.6-3.6 days less than other origins (ES, MG, RJ, MS, DF, GO)
-- it is late 1.5-9.7 points more often; where SP promise is equal or longer (CE, PE) the gap disappears.
-- Consistent with, not proof of, tighter estimates driving SP-origin delay rates; the data does not say how estimates were set.

-- E3. Weighted by SP orders per destination (cross-state only)

WITH d AS (
  SELECT customer_state,
    COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
    AVG(is_delayed::int) FILTER (WHERE seller_state='SP') AS sp_rate,
    AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP') AS other_rate,
    AVG(delivery_days) FILTER (WHERE seller_state='SP') AS sp_days,
    AVG(delivery_days) FILTER (WHERE seller_state<>'SP') AS other_days,
    AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state='SP') AS sp_prom,
    AVG(EXTRACT(EPOCH FROM (estimated_ts-purchase_ts))/86400.0) FILTER (WHERE seller_state<>'SP') AS other_prom
  FROM orders_enriched WHERE seller_state <> customer_state
  GROUP BY customer_state
  HAVING COUNT(*) FILTER (WHERE seller_state='SP') >= 100
     AND COUNT(*) FILTER (WHERE seller_state<>'SP') >= 100)
SELECT ROUND((100.0*SUM(sp_orders*sp_rate)/SUM(sp_orders))::numeric,2) AS actual_sp_pct,
  ROUND((100.0*SUM(sp_orders*other_rate)/SUM(sp_orders))::numeric,2) AS expected_if_like_others_pct,
  ROUND((SUM(sp_orders*sp_days)/SUM(sp_orders) - SUM(sp_orders*other_days)/SUM(sp_orders))::numeric,2) AS days_gap,
  ROUND((SUM(sp_orders*sp_prom)/SUM(sp_orders) - SUM(sp_orders*other_prom)/SUM(sp_orders))::numeric,2) AS promised_gap,
  ROUND(SUM(sp_orders*(sp_rate-other_rate))::numeric,0) AS excess_late_orders,
  ROUND((100.0*SUM(sp_orders*(sp_rate-other_rate))
        /(SELECT COUNT(*) FROM orders_enriched WHERE is_delayed))::numeric,1) AS excess_pct_of_all_delays
FROM d;
-- Results: excess_late_orders = 1,079, excess_pct_of_all_delays = 13.8
-- Findings: SP-origin cross-state orders to 20 destinations produce 1,079 more late orders than if they were as late as other
-- origins to the same destinations: about 13.8% of all late orders in the network. Denominator is all late orders;
-- numerator covers this segment only.

-- F. Excess late orders vs network average

SELECT route, orders, delayed_orders, delay_pct,
  ROUND((delayed_orders - orders*(SELECT AVG(is_delayed::int) FROM orders_enriched))::numeric,0) AS excess_late_orders,
  ROUND((100.0*(delayed_orders - orders*(SELECT AVG(is_delayed::int) FROM orders_enriched))
        /(SELECT COUNT(*) FROM orders_enriched WHERE is_delayed))::numeric,1) AS excess_pct_of_all_delays
FROM v_route_performance
ORDER BY excess_late_orders DESC LIMIT 10;
-- Findings: Excess late orders (late orders above the network 8.22% rate): SP > RJ 598 (7.7% of all late orders),
-- SP > BA 158, SP > ES 87, SP > CE 69, SP > SC 67, SP > MA 63, PR > RJ 57, SP > AL 46, SP > PA 34, SP > PI 33.
-- SP > RJ matches the next nine routes combined (614). The top 10 hold 1,212 excess orders (15.5% of all late orders):
-- delays are spread out, not concentrated in a few routes.
-- Ranking by excess differs from ranking by volume (SP > SP, healthy) and by rate (SP > AL, 254 orders, noisy).

-- F2. Route excess against the cross-state baseline (cross-state routes only)

SELECT route, orders, delayed_orders, delay_pct,
  ROUND((delayed_orders - orders*(SELECT AVG(is_delayed::int) FROM orders_enriched
                                   WHERE seller_state <> customer_state))::numeric,0) AS excess_vs_cross_state_avg
FROM v_route_performance
WHERE seller_state <> customer_state
ORDER BY excess_vs_cross_state_avg DESC LIMIT 10;
-- Results (excess vs cross-state average 9.39%): SP > RJ 504, SP > BA 131, SP > ES 71, SP > CE 58, SP > MA 58,
-- PR > RJ 46, SP > AL 43, SP > SC 40, SP > PI 29, SP > PA 26.
-- Findings: The top four routes keep their order under both baselines. SP > SC falls from 5th to 8th because most of
-- its excess under the network average came from cross-state orders being later in general.
-- SP > RJ has about 500-600 excess late orders (about 6.5-7.7% of all late orders) depending on the baseline.

-- G. Decompose SP > RJ excess: destination effect vs SP-specific

WITH n AS (SELECT AVG(is_delayed::int) AS net FROM orders_enriched),
r AS (
  SELECT COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
    AVG(is_delayed::int) FILTER (WHERE seller_state='SP') AS sp_rate,
    AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP') AS other_rate
  FROM orders_enriched WHERE customer_state='RJ' AND seller_state<>'RJ')
SELECT ROUND((sp_orders*(sp_rate - net))::numeric,0) AS total_excess,
  ROUND((sp_orders*(other_rate - net))::numeric,0) AS destination_effect,
  ROUND((sp_orders*(sp_rate - other_rate))::numeric,0) AS sp_specific
FROM r, n;
-- Results: total_excess 598 = destination_effect 190 + sp_specific 408.
-- Baseline caveat: the network average (8.22%) includes fast same-state orders, so against it all cross-state routes look worse
-- and the destination share is overstated. Against the cross-state average (9.39%, see G2) the total is about 503, the destination
-- effect about 96 and the SP-specific part stays at 408.
-- Findings: the SP-origin effect on SP > RJ is about 408 late orders (about 5% of all late orders, 38% of the 1,079 SP excess in E3).

-- G2. Same decomposition against the cross-state baseline

WITH n AS (SELECT AVG(is_delayed::int) AS net FROM orders_enriched WHERE seller_state <> customer_state),
r AS (
  SELECT COUNT(*) FILTER (WHERE seller_state='SP') AS sp_orders,
    AVG(is_delayed::int) FILTER (WHERE seller_state='SP') AS sp_rate,
    AVG(is_delayed::int) FILTER (WHERE seller_state<>'SP') AS other_rate
  FROM orders_enriched WHERE customer_state='RJ' AND seller_state<>'RJ')
SELECT ROUND((sp_orders*(sp_rate - net))::numeric,0) AS total_excess,
  ROUND((sp_orders*(other_rate - net))::numeric,0) AS destination_effect,
  ROUND((sp_orders*(sp_rate - other_rate))::numeric,0) AS sp_specific
FROM r, n;
-- Results: total_excess 504 = destination_effect 96 + sp_specific 408.
-- Findings: On the fairer baseline, about 81% of SP > RJ's excess is SP-origin-specific (408 of 504) and about 19% is RJ being
-- a late destination for all origins (96). The SP-specific part is the same under both baselines because it compares SP with
-- other origins to the same destination (about 5% of all late orders, 38% of the 1,079 SP excess in E3).