BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;

CREATE OR REPLACE VIEW mart.mart_customers AS
WITH analysis_context AS (
    SELECT
        MAX(order_date) FILTER (WHERE is_recognized_sale) + 1 AS analysis_date
    FROM mart.mart_sales
),
first_recognized_orders AS (
    SELECT DISTINCT ON (customer_id)
        customer_id,
        channel_id AS acquisition_channel_id,
        channel_name AS acquisition_channel_name
    FROM mart.mart_sales
    WHERE is_recognized_sale
    ORDER BY customer_id, order_timestamp, order_id
),
customer_metrics AS (
    SELECT
        c.customer_id,
        c.first_name,
        c.last_name,
        CONCAT_WS(' ', c.first_name, c.last_name) AS customer_name,
        c.email,
        c.city,
        c.region,
        c.birth_date,
        c.gender,
        (c.registered_at AT TIME ZONE 'Europe/Moscow')::date AS registration_date,
        date_trunc(
            'month',
            c.registered_at AT TIME ZONE 'Europe/Moscow'
        )::date AS cohort_month,
        fro.acquisition_channel_id,
        fro.acquisition_channel_name,
        ac.analysis_date,
        COUNT(DISTINCT s.order_id) FILTER (WHERE s.is_recognized_sale)
            AS frequency_orders,
        MIN(s.order_date) FILTER (WHERE s.is_recognized_sale) AS first_purchase_date,
        MAX(s.order_date) FILTER (WHERE s.is_recognized_sale) AS last_purchase_date,
        COALESCE(SUM(s.gross_revenue), 0) AS lifetime_gross_revenue,
        COALESCE(SUM(s.discount_amount), 0) AS lifetime_discount_amount,
        COALESCE(SUM(s.return_amount), 0) AS lifetime_return_amount,
        COALESCE(SUM(s.net_revenue), 0) AS lifetime_net_revenue,
        COALESCE(SUM(s.gross_profit), 0) AS lifetime_gross_profit
    FROM core.customers AS c
    CROSS JOIN analysis_context AS ac
    LEFT JOIN first_recognized_orders AS fro USING (customer_id)
    LEFT JOIN mart.mart_sales AS s USING (customer_id)
    GROUP BY
        c.customer_id,
        c.first_name,
        c.last_name,
        c.email,
        c.city,
        c.region,
        c.birth_date,
        c.gender,
        c.registered_at,
        fro.acquisition_channel_id,
        fro.acquisition_channel_name,
        ac.analysis_date
),
rfm_scores AS (
    SELECT
        customer_id,
        NTILE(5) OVER (
            ORDER BY (analysis_date - last_purchase_date) DESC, customer_id
        ) AS recency_score,
        NTILE(5) OVER (ORDER BY frequency_orders, customer_id) AS frequency_score,
        NTILE(5) OVER (ORDER BY lifetime_net_revenue, customer_id) AS monetary_score
    FROM customer_metrics
    WHERE frequency_orders > 0
),
scored_customers AS (
    SELECT
        cm.*,
        rs.recency_score,
        rs.frequency_score,
        rs.monetary_score
    FROM customer_metrics AS cm
    LEFT JOIN rfm_scores AS rs USING (customer_id)
)
SELECT
    customer_id,
    first_name,
    last_name,
    customer_name,
    email,
    city,
    region,
    birth_date,
    gender,
    registration_date,
    cohort_month,
    acquisition_channel_id,
    acquisition_channel_name,
    analysis_date,
    CASE
        WHEN last_purchase_date IS NOT NULL THEN analysis_date - last_purchase_date
    END AS recency_days,
    frequency_orders,
    frequency_orders AS recognized_order_count,
    frequency_orders > 1 AS is_repeat_customer,
    lifetime_net_revenue AS monetary_value,
    first_purchase_date,
    last_purchase_date,
    lifetime_gross_revenue,
    lifetime_discount_amount,
    lifetime_return_amount,
    lifetime_net_revenue,
    lifetime_gross_profit,
    ROUND(lifetime_net_revenue / NULLIF(frequency_orders, 0), 2)
        AS average_order_value,
    COALESCE(recency_score, 0) AS recency_score,
    COALESCE(frequency_score, 0) AS frequency_score,
    COALESCE(monetary_score, 0) AS monetary_score,
    CASE
        WHEN frequency_orders = 0 THEN '000'
        ELSE CONCAT(recency_score, frequency_score, monetary_score)
    END AS rfm_code,
    CASE
        WHEN frequency_orders = 0 THEN 'No purchases'
        WHEN recency_score >= 4 AND frequency_score >= 4 AND monetary_score >= 4
            THEN 'Champions'
        WHEN frequency_score >= 4 AND monetary_score >= 3 THEN 'Loyal customers'
        WHEN recency_score <= 2 AND frequency_score >= 3 THEN 'At risk'
        WHEN monetary_score = 5 THEN 'Big spenders'
        WHEN recency_score >= 4 AND frequency_score <= 2 THEN 'New customers'
        WHEN recency_score >= 3 THEN 'Promising'
        ELSE 'Needs attention'
    END AS customer_segment
FROM scored_customers;

COMMIT;
