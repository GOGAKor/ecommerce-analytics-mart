\set ON_ERROR_STOP on

BEGIN;

INSERT INTO core.customers (
    first_name,
    last_name,
    email,
    city,
    region,
    registered_at
)
VALUES ('Schema', 'Test', 'schema.test@example.com', 'Moscow', 'Moscow', now())
RETURNING customer_id AS test_customer_id \gset

INSERT INTO core.categories (category_name)
VALUES ('Schema test category')
RETURNING category_id AS test_category_id \gset

INSERT INTO core.products (
    category_id,
    product_name,
    sku,
    cost_price,
    retail_price
)
VALUES (:test_category_id, 'Schema test product', 'SCHEMA-TEST-001', 70.00, 100.00)
RETURNING product_id AS test_product_id \gset

INSERT INTO core.marketing_channels (channel_name, channel_type)
VALUES ('Schema test channel', 'organic')
RETURNING channel_id AS test_channel_id \gset

INSERT INTO core.orders (customer_id, channel_id, order_status, delivery_city)
VALUES (:test_customer_id, :test_channel_id, 'paid', 'Moscow')
RETURNING order_id AS test_order_id \gset

INSERT INTO core.order_items (
    order_id,
    product_id,
    quantity,
    unit_price,
    discount_amount
)
VALUES (:test_order_id, :test_product_id, 2, 100.00, 25.00)
RETURNING order_item_id AS test_order_item_id, line_total AS actual_line_total \gset

DO $$
BEGIN
    IF :'actual_line_total'::numeric <> 175.00::numeric THEN
        RAISE EXCEPTION 'line_total contract failed: expected 175.00, got %', :'actual_line_total';
    END IF;
END
$$;

INSERT INTO core.payments (order_id, payment_method, payment_status, amount, paid_at)
VALUES (:test_order_id, 'card', 'succeeded', 175.00, now());

INSERT INTO core.shipments (order_id, shipping_method, shipment_status, shipping_cost)
VALUES (:test_order_id, 'courier', 'pending', 10.00);

INSERT INTO core.returns (
    order_item_id,
    quantity,
    return_reason,
    return_status,
    refund_amount
)
VALUES (:test_order_item_id, 1, 'damaged', 'requested', 87.50);

ROLLBACK;

