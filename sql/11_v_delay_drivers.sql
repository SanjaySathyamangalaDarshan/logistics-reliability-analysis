-- ===============================
-- Created a delay drivers view
-- ===============================

CREATE OR REPLACE VIEW v_delay_drivers AS
WITH w AS (
  SELECT i.order_id, SUM(NULLIF(p.product_weight_g,'')::numeric) AS weight_g
  FROM raw_order_items i JOIN raw_products p USING (product_id)
  GROUP BY i.order_id)
SELECT e.order_id, e.is_delayed, e.delay_days, e.delivery_days, e.purchase_ts,
  EXTRACT(ISODOW FROM e.purchase_ts) AS weekday,
  e.freight_value, e.item_value, e.items, w.weight_g, d.distance_km,
  (DATE_TRUNC('month', e.purchase_ts)::date IN ('2017-11-01','2018-02-01','2018-03-01')) AS spike_month
FROM orders_enriched e
LEFT JOIN w USING (order_id)
LEFT JOIN v_order_distance d USING (order_id);

-- Why this view exists: Earlier views summarize routes, states, months, or bottlenecks, so none
-- put every candidate delay driver on one order-level row. It combines orders_enriched,
-- pre-aggregated order weight (avoiding multi-item join fan-out), Haversine distance, weekday,
-- and a shared spike_month flag so Python and Power BI read one consistent feature table.
-- Earlier views sliced delays separately (states, routes, months, bottlenecks);
-- v_delay_drivers puts order-level candidate drivers (distance, weight, freight,
-- weekday, spike_month) on one row per order for Python/Power BI.

