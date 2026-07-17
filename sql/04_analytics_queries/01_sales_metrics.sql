\set ON_ERROR_STOP on

-- Q01: What are the store's headline recognized-sales KPIs?
-- Grain: one row through the last complete reporting month, matching Power BI.
WITH fact_range AS (
    SELECT MAX(order_date) AS max_fact_date
    FROM mart.mart_sales
),
reporting_context AS (
    SELECT
        CASE
            WHEN max_fact_date = (
                date_trunc('month', max_fact_date)
                + interval '1 month - 1 day'
            )::date
                THEN max_fact_date
            ELSE (
                date_trunc('month', max_fact_date) - interval '1 day'
            )::date
        END AS last_complete_date
    FROM fact_range
)
SELECT
    COUNT(DISTINCT s.order_id) FILTER (WHERE s.is_recognized_sale)
        AS recognized_orders,
    SUM(s.sold_quantity) AS items_sold,
    ROUND(SUM(s.net_revenue), 2) AS net_revenue,
    ROUND(SUM(s.gross_profit), 2) AS gross_profit,
    ROUND(
        100.0 * SUM(s.gross_profit) / NULLIF(SUM(s.net_revenue), 0),
        2
    ) AS gross_margin_pct
FROM mart.mart_sales AS s
CROSS JOIN reporting_context AS rc
WHERE s.order_date <= rc.last_complete_date;

-- Q02: How do revenue and profit change month by month?
-- Grain: one calendar month; month_start makes the time series reproducible.
SELECT
    month_start,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(gross_profit), 2) AS gross_profit,
    ROUND(100.0 * SUM(gross_profit) / NULLIF(SUM(net_revenue), 0), 2) AS gross_margin_pct
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY month_start
ORDER BY month_start;

-- Q03: How many recognized orders and sold units are generated each month?
-- Grain: one calendar month.
SELECT
    month_start,
    COUNT(DISTINCT order_id) AS recognized_orders,
    SUM(sold_quantity) AS sold_items,
    SUM(net_quantity) AS net_items
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY month_start
ORDER BY month_start;

-- Q04: What is monthly average order value (AOV)?
-- Grain: one calendar month after first reducing order items to one row per order.
WITH order_totals AS (
    SELECT
        order_id,
        month_start,
        SUM(net_revenue) AS order_net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY order_id, month_start
)
SELECT
    month_start,
    COUNT(*) AS recognized_orders,
    ROUND(SUM(order_net_revenue) / NULLIF(COUNT(*), 0), 2) AS average_order_value
FROM order_totals
GROUP BY month_start
ORDER BY month_start;

-- Q05: Which ten order dates produced the most net revenue?
-- Grain: one order date; deterministic tie-break is the date itself.
SELECT
    order_date,
    COUNT(DISTINCT order_id) AS recognized_orders,
    ROUND(SUM(net_revenue), 2) AS net_revenue
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY order_date
ORDER BY net_revenue DESC, order_date
LIMIT 10;

-- Q06: How does the order-status funnel translate into recognized revenue?
-- Grain: one order status; FILTER separates recognized orders without hiding other statuses.
SELECT
    order_status,
    COUNT(DISTINCT order_id) AS created_orders,
    COUNT(DISTINCT order_id) FILTER (WHERE is_recognized_sale) AS recognized_orders,
    ROUND(SUM(net_revenue), 2) AS net_revenue
FROM mart.mart_sales
GROUP BY order_status
ORDER BY created_orders DESC, order_status;

-- Q07: Which delivery cities generate the most revenue?
-- Grain: one delivery city.
SELECT
    delivery_city,
    COUNT(DISTINCT order_id) AS recognized_orders,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(net_revenue) / NULLIF(COUNT(DISTINCT order_id), 0), 2) AS average_order_value
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY delivery_city
ORDER BY net_revenue DESC, delivery_city;

-- Q08: Which categories lead sales and profitability?
-- Grain: one current product category.
SELECT
    category_id,
    category_name,
    SUM(net_quantity) AS net_items,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(gross_profit), 2) AS gross_profit
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY category_id, category_name
ORDER BY net_revenue DESC, category_id;

-- Q09: Which brands contribute the most net revenue?
-- Grain: one current product brand.
SELECT
    brand,
    COUNT(DISTINCT product_id) AS products_sold,
    COUNT(DISTINCT order_id) AS recognized_orders,
    ROUND(SUM(net_revenue), 2) AS net_revenue
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY brand
ORDER BY net_revenue DESC, brand;

-- Q10: What percentage of total revenue comes from each category?
-- Grain: one current product category; NULLIF protects an empty or zero-revenue dataset.
WITH category_revenue AS (
    SELECT
        category_id,
        category_name,
        SUM(net_revenue) AS net_revenue
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY category_id, category_name
)
SELECT
    category_id,
    category_name,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(100.0 * net_revenue / NULLIF(SUM(net_revenue) OVER (), 0), 2) AS revenue_share_pct
FROM category_revenue
ORDER BY net_revenue DESC, category_id;
