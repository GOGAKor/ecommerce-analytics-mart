BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;

CREATE OR REPLACE VIEW mart.mart_marketing AS
WITH order_financials AS (
    SELECT
        s.order_id,
        SUM(s.sold_quantity) AS sold_items,
        SUM(s.returned_quantity) AS returned_items,
        SUM(s.gross_revenue) AS gross_revenue,
        SUM(s.discount_amount) AS discount_amount,
        SUM(s.return_amount) AS return_amount,
        SUM(s.net_revenue) AS net_revenue,
        SUM(s.gross_profit) AS gross_profit
    FROM mart.mart_sales AS s
    GROUP BY s.order_id
),
order_metrics AS (
    SELECT
        o.order_id,
        o.customer_id,
        o.channel_id,
        mc.channel_name,
        mc.channel_type,
        o.order_date AT TIME ZONE 'Europe/Moscow' AS order_timestamp,
        date_trunc(
            'month', o.order_date AT TIME ZONE 'Europe/Moscow'
        )::date AS month_start,
        o.order_status,
        (
            o.order_status IN (
                'paid', 'processing', 'shipped', 'delivered', 'refunded'
            )
            AND order_financials.order_id IS NOT NULL
        ) AS is_recognized_sale,
        COALESCE(order_financials.sold_items, 0) AS sold_items,
        COALESCE(order_financials.returned_items, 0) AS returned_items,
        COALESCE(order_financials.gross_revenue, 0) AS gross_revenue,
        COALESCE(order_financials.discount_amount, 0) AS discount_amount,
        COALESCE(order_financials.return_amount, 0) AS return_amount,
        COALESCE(order_financials.net_revenue, 0) AS net_revenue,
        COALESCE(order_financials.gross_profit, 0) AS gross_profit
    FROM core.orders AS o
    LEFT JOIN core.marketing_channels AS mc USING (channel_id)
    LEFT JOIN order_financials USING (order_id)
),
payment_metrics AS (
    SELECT
        p.order_id,
        COUNT(*) AS payment_attempts,
        COUNT(*) FILTER (WHERE p.payment_status <> 'pending')
            AS resolved_payment_attempts,
        COUNT(*) FILTER (
            WHERE p.payment_status IN (
                'succeeded', 'partially_refunded', 'refunded'
            )
        )
            AS successful_payments
    FROM core.payments AS p
    GROUP BY p.order_id
),
shipment_metrics AS (
    SELECT
        sh.order_id,
        COUNT(*) FILTER (WHERE sh.shipment_status = 'delivered')
            AS delivered_shipments,
        COUNT(*) FILTER (
            WHERE sh.shipped_at IS NOT NULL AND sh.delivered_at IS NOT NULL
        ) AS completed_delivery_intervals,
        SUM(
            EXTRACT(epoch FROM sh.delivered_at - sh.shipped_at) / 86400.0
        ) FILTER (
            WHERE sh.shipped_at IS NOT NULL AND sh.delivered_at IS NOT NULL
        ) AS delivery_days_total
    FROM core.shipments AS sh
    GROUP BY sh.order_id
),
enriched_orders AS (
    SELECT
        om.*,
        COALESCE(pm.payment_attempts, 0) AS payment_attempts,
        COALESCE(pm.resolved_payment_attempts, 0) AS resolved_payment_attempts,
        COALESCE(pm.successful_payments, 0) AS successful_payments,
        COALESCE(sm.delivered_shipments, 0) AS delivered_shipments,
        COALESCE(sm.completed_delivery_intervals, 0)
            AS completed_delivery_intervals,
        COALESCE(sm.delivery_days_total, 0) AS delivery_days_total
    FROM order_metrics AS om
    LEFT JOIN payment_metrics AS pm ON pm.order_id = om.order_id
    LEFT JOIN shipment_metrics AS sm ON sm.order_id = om.order_id
),
first_recognized_orders AS (
    SELECT DISTINCT ON (customer_id)
        customer_id,
        order_id AS first_order_id
    FROM enriched_orders
    WHERE is_recognized_sale
    ORDER BY customer_id, order_timestamp, order_id
)
SELECT
    om.month_start,
    om.channel_id,
    COALESCE(om.channel_id, 0) AS channel_key,
    COALESCE(om.channel_name, 'Unattributed') AS channel_name,
    COALESCE(om.channel_type, 'unattributed') AS channel_type,
    COUNT(*) AS total_orders,
    COUNT(*) AS created_orders,
    COUNT(*) FILTER (WHERE om.is_recognized_sale) AS recognized_orders,
    COUNT(DISTINCT om.customer_id) AS customers,
    COUNT(DISTINCT om.customer_id) AS customers_count,
    COUNT(DISTINCT om.customer_id) FILTER (
        WHERE om.order_id = fro.first_order_id
    ) AS new_customers,
    COUNT(*) FILTER (
        WHERE om.is_recognized_sale
          AND om.order_id <> fro.first_order_id
    ) AS repeat_orders,
    COUNT(*) FILTER (WHERE om.order_status = 'cancelled') AS cancelled_orders,
    COUNT(*) FILTER (
        WHERE om.is_recognized_sale AND om.return_amount > 0
    ) AS returned_orders,
    SUM(om.sold_items) AS sold_items,
    SUM(om.returned_items) AS returned_items,
    SUM(om.payment_attempts) AS payment_attempts,
    SUM(om.resolved_payment_attempts) AS resolved_payment_attempts,
    SUM(om.successful_payments) AS successful_payments,
    SUM(om.delivered_shipments) AS delivered_shipments,
    SUM(om.completed_delivery_intervals) AS completed_delivery_intervals,
    SUM(om.gross_revenue) AS gross_revenue,
    SUM(om.discount_amount) AS discount_amount,
    SUM(om.return_amount) AS return_amount,
    SUM(om.net_revenue) AS net_revenue,
    SUM(om.gross_profit) AS gross_profit,
    ROUND(
        SUM(om.net_revenue)
        / NULLIF(COUNT(*) FILTER (WHERE om.is_recognized_sale), 0),
        2
    ) AS average_order_value,
    ROUND(
        100.0 * COUNT(*) FILTER (WHERE om.order_status = 'cancelled')
        / NULLIF(COUNT(*), 0),
        2
    ) AS cancel_rate_pct,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE om.is_recognized_sale AND om.return_amount > 0
        )
        / NULLIF(COUNT(*) FILTER (WHERE om.is_recognized_sale), 0),
        2
    ) AS return_rate_pct,
    ROUND(
        100.0 * SUM(om.successful_payments)
        / NULLIF(SUM(om.resolved_payment_attempts), 0),
        2
    ) AS payment_success_rate_pct,
    ROUND(
        SUM(om.delivery_days_total)
        / NULLIF(SUM(om.completed_delivery_intervals), 0),
        2
    ) AS average_delivery_days
FROM enriched_orders AS om
LEFT JOIN first_recognized_orders AS fro USING (customer_id)
GROUP BY
    month_start,
    om.channel_id,
    om.channel_name,
    om.channel_type;

COMMIT;
