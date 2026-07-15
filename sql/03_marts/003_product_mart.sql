BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;

CREATE OR REPLACE VIEW mart.mart_products AS
WITH analysis_context AS (
    SELECT
        MAX(order_date) FILTER (WHERE is_recognized_sale) + 1 AS analysis_date
    FROM mart.mart_sales
),
product_metrics AS (
    SELECT
        p.product_id,
        p.category_id,
        c.category_name,
        p.product_name,
        p.sku,
        p.brand,
        p.retail_price,
        p.cost_price AS current_cost_price,
        p.is_active,
        (p.added_at AT TIME ZONE 'Europe/Moscow')::date AS added_date,
        ac.analysis_date,
        COUNT(DISTINCT s.order_id) FILTER (WHERE s.is_recognized_sale) AS orders_count,
        COUNT(DISTINCT s.customer_id) FILTER (WHERE s.is_recognized_sale)
            AS purchasing_customer_count,
        COALESCE(SUM(s.quantity) FILTER (WHERE s.is_recognized_sale), 0)
            AS sold_quantity,
        COALESCE(SUM(s.returned_quantity), 0) AS returned_quantity,
        COALESCE(SUM(s.net_quantity), 0) AS net_quantity,
        COALESCE(SUM(s.sold_quantity) FILTER (
            WHERE s.order_date >= ac.analysis_date - 90
        ), 0) AS quantity_last_90_days,
        MAX(s.order_date) FILTER (WHERE s.is_recognized_sale) AS last_sale_date,
        COALESCE(SUM(s.gross_revenue), 0) AS gross_revenue,
        COALESCE(SUM(s.discount_amount), 0) AS discount_amount,
        COALESCE(SUM(s.return_amount), 0) AS return_amount,
        COALESCE(SUM(s.net_revenue), 0) AS net_revenue,
        COALESCE(SUM(s.net_cost), 0) AS net_cost,
        COALESCE(SUM(s.gross_profit), 0) AS gross_profit
    FROM core.products AS p
    JOIN core.categories AS c USING (category_id)
    CROSS JOIN analysis_context AS ac
    LEFT JOIN mart.mart_sales AS s USING (product_id)
    GROUP BY
        p.product_id,
        p.category_id,
        c.category_name,
        p.product_name,
        p.sku,
        p.brand,
        p.retail_price,
        p.cost_price,
        p.is_active,
        p.added_at,
        ac.analysis_date
),
revenue_windows AS (
    SELECT
        pm.*,
        SUM(net_revenue) OVER () AS total_net_revenue,
        SUM(net_revenue) OVER (
            ORDER BY net_revenue DESC, product_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_net_revenue
    FROM product_metrics AS pm
),
classified_products AS (
    SELECT
        rw.*,
        COALESCE(100 * net_revenue / NULLIF(total_net_revenue, 0), 0)
            AS revenue_share_pct_raw,
        COALESCE(100 * cumulative_net_revenue / NULLIF(total_net_revenue, 0), 0)
            AS cumulative_revenue_share_pct_raw
    FROM revenue_windows AS rw
)
SELECT
    product_id,
    category_id,
    category_name,
    product_name,
    sku,
    brand,
    retail_price,
    current_cost_price,
    is_active,
    added_date,
    analysis_date,
    orders_count,
    orders_count AS recognized_order_count,
    purchasing_customer_count,
    sold_quantity,
    returned_quantity,
    net_quantity,
    quantity_last_90_days,
    last_sale_date,
    gross_revenue,
    discount_amount,
    return_amount,
    net_revenue,
    net_cost,
    gross_profit,
    ROUND(100.0 * returned_quantity / NULLIF(sold_quantity, 0), 2)
        AS return_rate_pct,
    ROUND(100.0 * gross_profit / NULLIF(net_revenue, 0), 2)
        AS gross_margin_pct,
    ROUND(revenue_share_pct_raw, 2) AS revenue_share_pct,
    ROUND(cumulative_revenue_share_pct_raw, 2) AS cumulative_revenue_share_pct,
    CASE
        WHEN cumulative_revenue_share_pct_raw <= 80 THEN 'A'
        WHEN cumulative_revenue_share_pct_raw <= 95 THEN 'B'
        ELSE 'C'
    END AS abc_class,
    (
        last_sale_date IS NULL
        OR last_sale_date < analysis_date - 90
    ) AS is_slow_moving
FROM classified_products;

COMMIT;
