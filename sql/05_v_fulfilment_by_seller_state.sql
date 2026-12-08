-- =========================================================================
-- Creating a fulfilment by seller state view so Power BI can read it later
-- =========================================================================

CREATE OR REPLACE VIEW v_fulfilment_by_seller_state AS
SELECT seller_state, COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days))::numeric,1) AS median_delivery_days,
  ROUND((AVG(approval_hours) FILTER (WHERE stage_valid))::numeric,1) AS avg_approval_hours,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_transit_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct,
  RANK() OVER (ORDER BY AVG(handover_days) FILTER (WHERE stage_valid) DESC) AS slowest_handover_rank
FROM orders_enriched
GROUP BY seller_state
HAVING COUNT(*) >= 100;

SELECT * FROM v_fulfilment_by_seller_state ORDER BY slowest_handover_rank;

-- Findings:
-- 1. Seller side is concentrated: SP ships 67,346 orders (about 71% of the view); only 13 seller states have 100+ orders.
-- 2. Handover is flat (1.7 to 3.1 days) in 12 of 13 seller states. MA is the outlier at 4.7 days
--    (network average 2.8) and also has the highest delay rate (23.20% vs 8.22% overall).
-- 3. MA has only 388 orders (about 90 late orders, roughly 1% of all late orders): a targeted fix, not a volume priority.
-- 4. Outside MA, handover time does not track delay rate (PE: 1.7 days, 4.50% late; PR and RS: 3.1 days, 6.64% and 4.38%).
-- 5. SP-origin orders are late 8.88% vs 4-7% for most other origins, same-vs-cross mix does not explain this (query G); destination mix is tested further, tested in route analysis (Day 6).

