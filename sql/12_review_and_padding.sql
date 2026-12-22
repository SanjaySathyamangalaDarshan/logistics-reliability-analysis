-- ==================================================================================================
-- Review scores vs. lateness, spike-month check, cost share, and estimate padding
-- Note: review_score reflects the latest review per order; all links are observational associations.
-- ==================================================================================================

-- A. Review score by lateness

SELECT
    CASE
        WHEN delay_days <= 0 THEN '0: on time'
        WHEN delay_days <= 3 THEN '1: 1-3 days late'
        WHEN delay_days <= 7 THEN '2: 4-7 days late'
        ELSE '3: 8+ days late'
    END AS lateness,
    COUNT(*) AS orders,
    COUNT(review_score) AS reviewed,
    ROUND(AVG(review_score)::numeric, 2) AS avg_score,
    ROUND(100.0 * AVG((review_score <= 2)::int), 1) AS pct_1_2_stars
FROM orders_enriched
GROUP BY 1
ORDER BY 1;
-- Results: on time 87,127 orders (86,661 reviewed), avg 4.32, 8.7% 1-2 stars; 1-3 days late 2,652 (2,627), 3.77, 19.0%;
-- 4-7 days late 1,811 (1,765), 2.32, 61.2%; 8+ days late 3,341 (3,249), 1.73, 78.4%. 94,302 of 94,931 orders (99.3%) have a review.
-- Findings: Review score falls with lateness: -0.55 stars at 1-3 days late, a further -1.45 at 4-7 days, and 1.73 at 8+ days (2.59 below on time).
-- The share of 1-2 star reviews rises from 8.7% to 78.4%. The sharpest drop is between 1-3 and 4-7 days late.
-- Caveat: association only; review scores also reflect product, price and seller.

-- B. Same split by period (is the gap just a spike-month effect?)

SELECT
    spike_month,
    is_delayed,
    COUNT(*) AS orders,
    ROUND(AVG(review_score)::numeric, 2) AS avg_score,
    ROUND(100.0 * AVG((review_score <= 2)::int), 1) AS pct_1_2_stars
FROM (
    SELECT
        o.*,
        (DATE_TRUNC('month', purchase_ts)::date IN ('2017-11-01', '2018-02-01', '2018-03-01')) AS spike_month
    FROM orders_enriched o
)
GROUP BY 1, 2
ORDER BY 1, 2;
-- Results : Normal months: on time 70,091 orders, avg 4.33, 8.4% 1-2 stars; late 4,227 orders, avg 2.81, 47.4% 1-2 stars.
-- Spike months: on time 17,036 orders, avg 4.25, 9.6% 1-2 stars; late 3,577 orders, avg 2.28, 61.8% 1-2 stars.
-- Findings: The review drop for late orders holds in both periods, so it is not a spike-month artefact: -1.52 stars in normal months
-- (4.33 to 2.81; 1-2 star reviews 8.4% to 47.4%) and -1.97 in spike months (4.25 to 2.28; 9.6% to 61.8%).
-- Caveat: association only; review scores also reflect product, price and seller. The larger spike-month drop may partly reflect how late the orders were.

-- C. How much of the dissatisfaction comes from late orders?

SELECT
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE review_score <= 2 AND is_delayed)
        / NULLIF(COUNT(*) FILTER (WHERE review_score <= 2), 0),
        1
    ) AS pct_of_1_2_stars_from_late_orders,
    ROUND(100.0 * COUNT(*) FILTER (WHERE is_delayed) / NULLIF(COUNT(*), 0), 1) AS pct_of_orders_late
FROM orders_enriched
WHERE review_score IS NOT NULL;
-- Results : 35.5% of all 1-2 star reviews come from late orders, even though late orders are only 8.1% of reviewed orders.
-- Findings: Late orders are 8.1% of reviewed orders but 35.5% of all 1-2 star reviews (about 4x their share), so about 64.5% of bad reviews
-- come from on-time orders. Lateness is a major association with dissatisfaction but not the only one.

-- D. Distribution of early/late arrival (padding check)

SELECT
    CASE
        WHEN delay_days > 0 THEN '0: late'
        WHEN delay_days > -3 THEN '1: on time, under 3 days early'
        WHEN delay_days > -10 THEN '2: 3-10 days early'
        ELSE '3: 10+ days early'
    END AS arrival,
    COUNT(*) AS orders,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM orders_enriched
GROUP BY 1
ORDER BY 1;
-- Results : 0: late = 7,804 orders (8.2%); 1: on time, under 3 days early = 4,719 (5.0%);
-- 2: 3-10 days early = 26,495 (27.9%); 3: 10+ days early = 55,913 (58.9%).
-- Findings: Delivery estimates are heavily padded: 58.9% of orders arrive 10+ days early and 86.8% at least 3 days early; only 5.0% land
-- within 3 days of the promise. Consistent with the monthly baseline (promised 22-25 days vs about 12.6 actual)

-- E. On-time orders only: review score by actual delivery time

SELECT
    CASE
        WHEN delivery_days < 7 THEN '1: under 7 days'
        WHEN delivery_days < 14 THEN '2: 7-14 days'
        WHEN delivery_days < 21 THEN '3: 14-21 days'
        ELSE '4: 21+ days'
    END AS actual_time,
    COUNT(*) AS orders,
    ROUND(AVG(review_score)::numeric, 2) AS avg_score,
    ROUND(100.0 * AVG((review_score <= 2)::int), 1) AS pct_1_2_stars
FROM orders_enriched
WHERE NOT is_delayed
GROUP BY 1
ORDER BY 1;
-- Results: On-time orders only: 1: under 7 days = 25,276 orders, avg 4.45, 6.6% 1-2 stars;
-- 2: 7-14 days = 39,058 orders, avg 4.34, 8.3% 1-2 stars; 3: 14-21 days = 16,653 orders, avg 4.19, 10.3% 1-2 stars;
-- 4: 21+ days = 6,140 orders, avg 3.93, 15.2% 1-2 stars.
-- Findings: Among on-time orders, review score falls from 4.45 (under 7 days) to 3.93 (21+ days) and 1-2 star reviews rise from 6.6% to 15.2%.
-- On-time orders that took 21+ days (3.93) score close to orders 1-3 days late (3.77). A padded estimate therefore hides dissatisfaction,
-- and "on-time rate" alone is a misleading KPI; the dashboard shows delivery days next to it.
-- Caveat: association only; slow on-time orders are also the far routes with different products and sellers, and the effect (-0.52 stars)
-- is small next to being late (-2.59)