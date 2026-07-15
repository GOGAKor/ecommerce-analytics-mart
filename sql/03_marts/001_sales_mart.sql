BEGIN;

CREATE SCHEMA IF NOT EXISTS mart;

CREATE OR REPLACE VIEW mart.mart_sales AS
WITH refunded_returns AS (
    SELECT
        r.order_item_id,
        SUM(r.quantity) AS returned_quantity,
        SUM(r.refund_amount) AS return_amount
    FROM core.returns AS r
    WHERE r.return_status = 'refunded'
    GROUP BY order_item_id
),
sales_base AS (
    SELECT
        oi.order_item_id,
        oi.order_id,
        o.customer_id,
        oi.product_id,
        p.category_id,
        o.channel_id,
        o.promocode_id,
        (o.order_date AT TIME ZONE 'Europe/Moscow')::date AS order_date,
        o.order_date AT TIME ZONE 'Europe/Moscow' AS order_timestamp,
        o.order_status,
        o.delivery_city,
        oi.quantity,
        oi.unit_price,
        oi.unit_cost,
        oi.discount_amount,
        COALESCE(rr.returned_quantity, 0)::integer AS refunded_quantity,
        COALESCE(rr.return_amount, 0)::numeric(14, 2) AS refunded_amount,
        o.order_status IN ('paid', 'processing', 'shipped', 'delivered', 'refunded')
            AS is_recognized_sale,
        p.product_name,
        p.sku,
        p.brand,
        c.category_name,
        mc.channel_name,
        mc.channel_type,
        pc.code AS promocode
    FROM core.order_items AS oi
    JOIN core.orders AS o USING (order_id)
    JOIN core.products AS p USING (product_id)
    JOIN core.categories AS c USING (category_id)
    LEFT JOIN core.marketing_channels AS mc USING (channel_id)
    LEFT JOIN core.promocodes AS pc USING (promocode_id)
    LEFT JOIN refunded_returns AS rr USING (order_item_id)
)
SELECT
    order_item_id,
    order_id,
    customer_id,
    product_id,
    category_id,
    channel_id,
    promocode_id,
    order_date,
    order_timestamp,
    date_trunc('month', order_timestamp)::date AS month_start,
    EXTRACT(quarter FROM order_timestamp)::integer AS order_quarter,
    EXTRACT(year FROM order_timestamp)::integer AS order_year,
    order_status,
    delivery_city,
    quantity,
    CASE WHEN is_recognized_sale THEN quantity ELSE 0 END AS sold_quantity,
    unit_price,
    unit_cost,
    CASE WHEN is_recognized_sale THEN discount_amount ELSE 0 END
        AS discount_amount,
    CASE WHEN is_recognized_sale THEN refunded_quantity ELSE 0 END
        AS returned_quantity,
    CASE
        WHEN is_recognized_sale THEN quantity - refunded_quantity
        ELSE 0
    END AS net_quantity,
    CASE WHEN is_recognized_sale THEN refunded_amount ELSE 0 END
        AS return_amount,
    is_recognized_sale,
    product_name,
    sku,
    brand,
    category_name,
    channel_name,
    channel_type,
    promocode,
    CASE
        WHEN is_recognized_sale THEN quantity * unit_price
        ELSE 0
    END AS gross_revenue,
    CASE
        WHEN is_recognized_sale THEN (quantity * unit_price) - discount_amount
        ELSE 0
    END AS sales_revenue,
    CASE
        WHEN is_recognized_sale
            THEN (quantity * unit_price) - discount_amount - refunded_amount
        ELSE 0
    END AS net_revenue,
    CASE
        WHEN is_recognized_sale THEN quantity * unit_cost
        ELSE 0
    END AS gross_cost,
    CASE
        WHEN is_recognized_sale THEN refunded_quantity * unit_cost
        ELSE 0
    END AS returned_cost,
    CASE
        WHEN is_recognized_sale THEN (quantity - refunded_quantity) * unit_cost
        ELSE 0
    END AS net_cost,
    CASE
        WHEN is_recognized_sale THEN
            (quantity * unit_price)
            - discount_amount
            - refunded_amount
            - ((quantity - refunded_quantity) * unit_cost)
        ELSE 0
    END AS gross_profit,
    ROUND(
        100
        * CASE
            WHEN is_recognized_sale THEN
                (quantity * unit_price)
                - discount_amount
                - refunded_amount
                - ((quantity - refunded_quantity) * unit_cost)
            ELSE 0
        END
        / NULLIF(
            CASE
                WHEN is_recognized_sale
                    THEN (quantity * unit_price) - discount_amount - refunded_amount
                ELSE 0
            END,
            0
        ),
        2
    ) AS gross_margin_pct
FROM sales_base;

COMMIT;
