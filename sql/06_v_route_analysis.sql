-- ===================
-- Route view creation
-- ===================

CREATE OR REPLACE VIEW v_route_performance AS
SELECT route, seller_state, customer_state,
  COUNT(*) AS orders,
  COUNT(*) FILTER (WHERE is_delayed) AS delayed_orders,
  ROUND(100.0*AVG(is_delayed::int),2) AS delay_pct,
  ROUND(AVG(delivery_days)::numeric,1) AS avg_delivery_days,
  ROUND((AVG(handover_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_handover_days,
  ROUND((AVG(transit_days) FILTER (WHERE stage_valid))::numeric,1) AS avg_transit_days,
  ROUND(100.0*COUNT(*) FILTER (WHERE is_delayed)
        / (SELECT COUNT(*) FROM orders_enriched WHERE is_delayed),2) AS pct_of_all_delays,
  RANK() OVER (ORDER BY COUNT(*) FILTER (WHERE is_delayed) DESC) AS late_volume_rank,
  RANK() OVER (ORDER BY AVG(is_delayed::int) DESC) AS delay_rate_rank
FROM orders_enriched
GROUP BY route, seller_state, customer_state
HAVING COUNT(*) >= 100;