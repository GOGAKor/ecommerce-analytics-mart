\set ON_ERROR_STOP on

-- Q11: How many customers and how much value sit in each RFM segment?
-- Grain: one RFM customer segment, including customers who never purchased.
SELECT
    customer_segment,
    COUNT(*) AS customers,
    ROUND(SUM(lifetime_net_revenue), 2) AS lifetime_net_revenue,
    ROUND(AVG(average_order_value), 2) AS average_order_value
FROM mart.mart_customers
GROUP BY customer_segment
ORDER BY lifetime_net_revenue DESC, customer_segment;

-- Q12: Who are the highest-value customers by net customer lifetime value (CLV)?
-- Grain: one customer; customer_id provides a deterministic tie-break.
SELECT
    customer_id,
    customer_name,
    region,
    recognized_order_count,
    ROUND(lifetime_net_revenue, 2) AS customer_lifetime_value,
    ROUND(average_order_value, 2) AS average_order_value,
    customer_segment
FROM mart.mart_customers
WHERE recognized_order_count > 0
ORDER BY customer_lifetime_value DESC, customer_id
LIMIT 20;

-- Q13: What share of purchasing customers has bought more than once?
-- Grain: one portfolio-level row; denominator excludes customers without purchases.
SELECT
    COUNT(*) FILTER (WHERE recognized_order_count > 0) AS purchasing_customers,
    COUNT(*) FILTER (WHERE is_repeat_customer) AS repeat_customers,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE is_repeat_customer)
        / NULLIF(COUNT(*) FILTER (WHERE recognized_order_count > 0), 0),
        2
    ) AS repeat_purchase_rate_pct
FROM mart.mart_customers;

-- Q14: How large and valuable are customer registration cohorts?
-- Grain: one registration cohort month.
SELECT
    cohort_month,
    COUNT(*) AS registered_customers,
    COUNT(*) FILTER (WHERE recognized_order_count > 0) AS purchasing_customers,
    ROUND(SUM(lifetime_net_revenue), 2) AS lifetime_net_revenue,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE recognized_order_count > 0)
        / NULLIF(COUNT(*), 0),
        2
    ) AS registration_to_purchase_pct
FROM mart.mart_customers
GROUP BY cohort_month
ORDER BY cohort_month;

-- Q15: Which acquisition channels attract customers with the best CLV and repeat rate?
-- Grain: one first-purchase acquisition channel.
SELECT
    COALESCE(acquisition_channel_name, 'Never purchased') AS acquisition_channel,
    COUNT(*) FILTER (WHERE recognized_order_count > 0) AS acquired_customers,
    ROUND(AVG(lifetime_net_revenue) FILTER (WHERE recognized_order_count > 0), 2) AS average_clv,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE is_repeat_customer)
        / NULLIF(COUNT(*) FILTER (WHERE recognized_order_count > 0), 0),
        2
    ) AS repeat_customer_rate_pct
FROM mart.mart_customers
GROUP BY acquisition_channel_name
ORDER BY average_clv DESC NULLS LAST, acquisition_channel;

-- Q16: Where are purchasing customers concentrated geographically?
-- Grain: one customer region and city.
SELECT
    region,
    city,
    COUNT(*) AS customers,
    COUNT(*) FILTER (WHERE recognized_order_count > 0) AS purchasing_customers,
    ROUND(SUM(lifetime_net_revenue), 2) AS lifetime_net_revenue
FROM mart.mart_customers
GROUP BY region, city
ORDER BY lifetime_net_revenue DESC, region, city;

-- Q17: What is monthly cohort retention after each customer's first purchase?
-- Grain: first-purchase cohort month x integer months since first purchase.
WITH purchasing_customers AS (
    SELECT
        customer_id,
        date_trunc('month', first_purchase_date)::date AS cohort_month,
        date_trunc('month', analysis_date)::date AS analysis_month
    FROM mart.mart_customers
    WHERE first_purchase_date IS NOT NULL
), customer_months AS (
    SELECT DISTINCT
        c.customer_id,
        c.cohort_month,
        s.month_start AS activity_month
    FROM purchasing_customers AS c
    JOIN mart.mart_sales AS s
      ON s.customer_id = c.customer_id
     AND s.is_recognized_sale
), cohort_activity AS (
    SELECT
        cohort_month,
        activity_month,
        (
            EXTRACT(YEAR FROM AGE(activity_month, cohort_month)) * 12
            + EXTRACT(MONTH FROM AGE(activity_month, cohort_month))
        )::integer AS cohort_month_number,
        COUNT(*) AS active_customers
    FROM customer_months
    GROUP BY cohort_month, activity_month
), cohort_sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM purchasing_customers
    GROUP BY cohort_month
), cohort_limits AS (
    SELECT
        cohort_month,
        (
            EXTRACT(YEAR FROM AGE(MAX(analysis_month), cohort_month)) * 12
            + EXTRACT(MONTH FROM AGE(MAX(analysis_month), cohort_month))
        )::integer AS maximum_month_number
    FROM purchasing_customers
    GROUP BY cohort_month
), cohort_grid AS (
    SELECT
        limits.cohort_month,
        month_number.cohort_month_number
    FROM cohort_limits AS limits
    CROSS JOIN LATERAL generate_series(
        0,
        limits.maximum_month_number
    ) AS month_number(cohort_month_number)
)
SELECT
    grid.cohort_month,
    grid.cohort_month_number,
    COALESCE(a.active_customers, 0) AS active_customers,
    s.cohort_size,
    ROUND(
        100.0 * COALESCE(a.active_customers, 0)
        / NULLIF(s.cohort_size, 0),
        2
    ) AS retention_pct
FROM cohort_grid AS grid
JOIN cohort_sizes AS s USING (cohort_month)
LEFT JOIN cohort_activity AS a
  ON a.cohort_month = grid.cohort_month
 AND a.cohort_month_number = grid.cohort_month_number
ORDER BY grid.cohort_month, grid.cohort_month_number;

-- Q18: Which valuable customers are at risk as of the mart's deterministic analysis date?
-- Grain: one purchasing customer with at least 90 recency days.
SELECT
    customer_id,
    customer_name,
    analysis_date,
    last_purchase_date,
    recency_days,
    frequency_orders,
    ROUND(monetary_value, 2) AS monetary_value,
    rfm_code,
    customer_segment
FROM mart.mart_customers
WHERE recognized_order_count > 0
  AND recency_days >= 90
ORDER BY monetary_value DESC, customer_id;
