\set ON_ERROR_STOP on

-- Q38: How does recognized net revenue accumulate through time?
-- Grain: one calendar month with a running total window.
WITH monthly_revenue AS (
    SELECT month_start, SUM(net_revenue) AS net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY month_start
)
SELECT
    month_start,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(
        SUM(net_revenue) OVER (
            ORDER BY month_start
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ),
        2
    ) AS cumulative_net_revenue
FROM monthly_revenue
ORDER BY month_start;

-- Q39: What is the three-month moving average of net revenue?
-- Grain: one calendar month; the frame includes the current and two preceding months.
WITH monthly_revenue_raw AS (
    SELECT month_start, SUM(net_revenue) AS net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY month_start
), month_spine AS (
    SELECT generate_series(
        MIN(month_start)::timestamp,
        MAX(month_start)::timestamp,
        INTERVAL '1 month'
    )::date AS month_start
    FROM monthly_revenue_raw
), monthly_revenue AS (
    SELECT
        spine.month_start,
        COALESCE(raw.net_revenue, 0) AS net_revenue
    FROM month_spine AS spine
    LEFT JOIN monthly_revenue_raw AS raw USING (month_start)
)
SELECT
    month_start,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(
        AVG(net_revenue) OVER (
            ORDER BY month_start
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ),
        2
    ) AS moving_average_3m
FROM monthly_revenue
ORDER BY month_start;

-- Q40: What is month-over-month (MoM) revenue growth?
-- Grain: one calendar month; LAG and NULLIF safely handle the first or zero-revenue month.
WITH monthly_revenue_raw AS (
    SELECT month_start, SUM(net_revenue) AS net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY month_start
), month_spine AS (
    SELECT generate_series(
        MIN(month_start)::timestamp,
        MAX(month_start)::timestamp,
        INTERVAL '1 month'
    )::date AS month_start
    FROM monthly_revenue_raw
), monthly_revenue AS (
    SELECT
        spine.month_start,
        COALESCE(raw.net_revenue, 0) AS net_revenue
    FROM month_spine AS spine
    LEFT JOIN monthly_revenue_raw AS raw USING (month_start)
), with_previous AS (
    SELECT
        month_start,
        net_revenue,
        LAG(net_revenue) OVER (ORDER BY month_start) AS previous_month_revenue
    FROM monthly_revenue
)
SELECT
    month_start,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(previous_month_revenue, 2) AS previous_month_revenue,
    ROUND(100.0 * (net_revenue - previous_month_revenue) / NULLIF(previous_month_revenue, 0), 2) AS mom_growth_pct
FROM with_previous
ORDER BY month_start;

-- Q41: Which customer orders were first purchases versus repeat purchases?
-- Grain: one recognized order after reducing order items to the order grain.
WITH customer_orders AS (
    SELECT
        customer_id,
        order_id,
        MIN(order_date) AS order_date,
        SUM(net_revenue) AS order_net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY customer_id, order_id
), sequenced AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        order_net_revenue,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_id
        ) AS customer_order_number
    FROM customer_orders
)
SELECT
    customer_id,
    order_id,
    order_date,
    ROUND(order_net_revenue, 2) AS order_net_revenue,
    customer_order_number,
    CASE WHEN customer_order_number = 1 THEN 'First purchase' ELSE 'Repeat purchase' END AS purchase_type
FROM sequenced
ORDER BY customer_id, customer_order_number, order_id;

-- Q42: Which three products lead each category by net revenue?
-- Grain: one ranked product; RANK preserves genuine revenue ties.
WITH ranked_products AS (
    SELECT
        product_id,
        sku,
        product_name,
        category_id,
        category_name,
        net_revenue,
        RANK() OVER (
            PARTITION BY category_id
            ORDER BY net_revenue DESC
        ) AS category_rank
    FROM mart.mart_products
)
SELECT
    category_id,
    category_name,
    category_rank,
    product_id,
    sku,
    product_name,
    ROUND(net_revenue, 2) AS net_revenue
FROM ranked_products
WHERE category_rank <= 3
ORDER BY category_id, category_rank, product_id;

-- Q43: How are purchasing customers distributed across monetary-value quintiles?
-- Grain: one RFM monetary quintile; deterministic customer_id tie-break stabilizes NTILE.
WITH monetary_quintiles AS (
    SELECT
        customer_id,
        monetary_value,
        NTILE(5) OVER (ORDER BY monetary_value DESC, customer_id) AS monetary_quintile
    FROM mart.mart_customers
    WHERE recognized_order_count > 0
)
SELECT
    monetary_quintile,
    COUNT(*) AS customers,
    ROUND(MIN(monetary_value), 2) AS minimum_monetary_value,
    ROUND(MAX(monetary_value), 2) AS maximum_monetary_value,
    ROUND(SUM(monetary_value), 2) AS total_monetary_value
FROM monetary_quintiles
GROUP BY monetary_quintile
ORDER BY monetary_quintile;

-- Q44: What seasonality appears by month of year, and how does each month compare YoY?
-- Grain: calendar year x month number; LAG compares the same month in the prior year.
WITH monthly_revenue AS (
    SELECT
        date_trunc('month', order_timestamp)::date AS month_start,
        SUM(net_revenue) AS net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY date_trunc('month', order_timestamp)::date
), seasonality AS (
    SELECT
        month_start,
        EXTRACT(YEAR FROM month_start)::integer AS year_number,
        EXTRACT(MONTH FROM month_start)::integer AS month_number,
        net_revenue
    FROM monthly_revenue
)
SELECT
    current_period.year_number,
    current_period.month_number,
    ROUND(current_period.net_revenue, 2) AS net_revenue,
    ROUND(prior_period.net_revenue, 2) AS prior_year_revenue,
    ROUND(
        100.0 * (current_period.net_revenue - prior_period.net_revenue)
        / NULLIF(prior_period.net_revenue, 0),
        2
    ) AS yoy_growth_pct
FROM seasonality AS current_period
LEFT JOIN seasonality AS prior_period
  ON prior_period.month_start
     = (current_period.month_start - INTERVAL '1 year')::date
ORDER BY current_period.year_number, current_period.month_number;

-- Q45: How concentrated is revenue among products along the cumulative revenue curve?
-- Grain: one product ordered from highest to lowest revenue; useful for independent ABC validation.
WITH contribution_curve AS (
    SELECT
        product_id,
        sku,
        product_name,
        net_revenue,
        SUM(net_revenue) OVER (
            ORDER BY net_revenue DESC, product_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_net_revenue,
        SUM(net_revenue) OVER () AS portfolio_net_revenue
    FROM mart.mart_products
)
SELECT
    product_id,
    sku,
    product_name,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(100.0 * net_revenue / NULLIF(portfolio_net_revenue, 0), 2) AS revenue_share_pct,
    ROUND(100.0 * cumulative_net_revenue / NULLIF(portfolio_net_revenue, 0), 2) AS cumulative_revenue_share_pct
FROM contribution_curve
ORDER BY net_revenue DESC, product_id;
