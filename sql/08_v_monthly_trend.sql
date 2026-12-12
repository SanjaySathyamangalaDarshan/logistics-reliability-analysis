CREATE OR REPLACE VIEW v_monthly_delay AS
WITH m AS (
  SELECT DATE_TRUNC('month', purchase_ts)::date AS month,
    COUNT(*) AS orders,
    COUNT(*) FILTER (WHERE is_delayed) AS delayed_orders,
    AVG(delivery_days) AS avg_days
  FROM orders_enriched GROUP BY 1)
SELECT month, orders, delayed_orders,
  ROUND(100.0*delayed_orders/orders,2) AS delay_pct,
  ROUND(avg_days::numeric,1) AS avg_delivery_days,
  ROUND(100.0*SUM(delayed_orders) OVER w / SUM(orders) OVER w,2) AS delay_pct_3m_rolling,
  ROUND((100.0*delayed_orders/orders
         - LAG(100.0*delayed_orders/orders) OVER (ORDER BY month))::numeric,2) AS mom_change_pts
FROM m
WINDOW w AS (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW);

SELECT * FROM v_monthly_delay ORDER BY month;
-- Findings: Delay rate is 3-8% for most of 2017, then spikes in Nov 2017 (14.45%), Feb 2018 (16.08%) and Mar 2018 (21.57%).
-- These three months hold 3,577 of 7,804 late orders (45.8%) from 21.7% of orders; the other 17 months run at about 5.7%.
-- Nov 2017 volume is +63% over Oct (peak demand). Feb and Mar 2018 volume is normal, so those spikes are not volume-driven.
-- Apr 2018 falls back to 5.41%. Rolling 3-month rate peaks at 14.72% (Mar 2018).
-- Caveat: Jun-Aug 2018 are less reliable (avg delivery days falls to 7.7 in Aug, likely because very late orders are not yet delivered).