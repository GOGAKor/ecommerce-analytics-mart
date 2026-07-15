\set ON_ERROR_STOP on

-- Q27: How does each marketing channel perform month by month?
-- Grain: channel x calendar month, matching mart_marketing's native grain.
SELECT
    month_start,
    channel_key,
    channel_name,
    created_orders,
    recognized_orders,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(average_order_value, 2) AS average_order_value
FROM mart.mart_marketing
ORDER BY month_start, channel_key;

-- Q28: Which channels create the most revenue over the full analysis period?
-- Grain: one marketing channel, including unattributed demand.
SELECT
    channel_key,
    channel_name,
    channel_type,
    SUM(recognized_orders) AS recognized_orders,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(net_revenue) / NULLIF(SUM(recognized_orders), 0), 2) AS average_order_value
FROM mart.mart_marketing
GROUP BY channel_key, channel_name, channel_type
ORDER BY net_revenue DESC, channel_key;

-- Q29: Which channels consistently acquire new customers?
-- Grain: one channel x calendar month.
SELECT
    month_start,
    channel_key,
    channel_name,
    new_customers,
    customers_count,
    ROUND(100.0 * new_customers / NULLIF(customers_count, 0), 2) AS new_customer_share_pct
FROM mart.mart_marketing
ORDER BY month_start, new_customers DESC, channel_key;

-- Q30: Which channels encourage repeat ordering?
-- Grain: one marketing channel across all months.
SELECT
    channel_key,
    channel_name,
    SUM(recognized_orders) AS recognized_orders,
    SUM(repeat_orders) AS repeat_orders,
    ROUND(100.0 * SUM(repeat_orders) / NULLIF(SUM(recognized_orders), 0), 2) AS repeat_order_rate_pct
FROM mart.mart_marketing
GROUP BY channel_key, channel_name
ORDER BY repeat_order_rate_pct DESC NULLS LAST, channel_key;

-- Q31: Where in the monthly channel funnel are cancellation rates highest?
-- Grain: one channel x calendar month with at least one created order.
SELECT
    month_start,
    channel_key,
    channel_name,
    created_orders,
    cancelled_orders,
    ROUND(100.0 * cancelled_orders / NULLIF(created_orders, 0), 2) AS cancel_rate_pct
FROM mart.mart_marketing
WHERE created_orders > 0
ORDER BY cancel_rate_pct DESC NULLS LAST, month_start, channel_key;

-- Q32: How material is unattributed traffic to the business?
-- Grain: one portfolio-level row comparing unattributed channel_key 0 with all channels.
SELECT
    COALESCE(
        SUM(created_orders) FILTER (WHERE channel_key = 0),
        0
    ) AS unattributed_created_orders,
    ROUND(
        COALESCE(SUM(net_revenue) FILTER (WHERE channel_key = 0), 0),
        2
    ) AS unattributed_net_revenue,
    ROUND(
        100.0 * COALESCE(
            SUM(net_revenue) FILTER (WHERE channel_key = 0),
            0
        )
        / NULLIF(SUM(net_revenue), 0),
        2
    ) AS unattributed_revenue_share_pct
FROM mart.mart_marketing;
