-- ===========================================================================
-- Creating a fulfilment by customer state view so Power BI can read it later
-- ===========================================================================

CREATE OR REPLACE VIEW v_fulfilment_by_customer_state AS
SELECT customer_state, COUNT(*) AS orders,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY delivery_days))::numeric,1) AS median_delivery_days,
  ROUND((AVG(approval_hours) FILTER (WHERE stage_valid))::numeric,1) AS avg_approval_hours,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_transit_days,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct,
  RANK() OVER (ORDER BY AVG(delivery_days) DESC) AS slowest_rank
FROM orders_enriched
GROUP BY customer_state
HAVING COUNT(*) >= 100;

SELECT * FROM v_fulfilment_by_customer_state ORDER BY slowest_rank;
-- The HAVING COUNT(*) >= 100 filter keeps tiny states from producing misleading averages.
-- Findings:
-- 1. SP is the largest state (39,834 orders, about 42% of the view) and the fastest (8.8 days avg, 7.2 median).
-- 2. The slowest states are AM 26.4, AL 24.6, PA 23.8, MA 21.6 days.
-- 3. Handover is flat (2.3 to 3.1 days everywhere). Transit separates regions (5.6 days in SP, 23.5 in AM)
--    and accounts for essentially all of the AM vs SP gap.
-- 4. Slowest is not the same as most delayed: AL (24.11%) and MA (19.80%) have the highest delay rates,
--    while AM (slowest) is late only 4.14% of the time. AM and RO have few orders, so their rates are noisy.
-- 24 states are in the view; 3 states with under 100 orders (187 orders) are excluded.

