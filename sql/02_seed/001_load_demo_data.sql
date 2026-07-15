\set ON_ERROR_STOP on

BEGIN;

TRUNCATE TABLE
    core.returns,
    core.shipments,
    core.payments,
    core.order_items,
    core.orders,
    core.products,
    core.customers,
    core.promocodes,
    core.marketing_channels,
    core.categories
RESTART IDENTITY CASCADE;

\copy core.categories (category_id, parent_category_id, category_name, created_at) FROM 'data/processed/categories.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.marketing_channels (channel_id, channel_name, channel_type, is_active, created_at) FROM 'data/processed/marketing_channels.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.promocodes (promocode_id, code, discount_type, discount_value, valid_from, valid_to, is_active, created_at) FROM 'data/processed/promocodes.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.customers (customer_id, first_name, last_name, email, city, region, birth_date, gender, registered_at, created_at, updated_at) FROM 'data/processed/customers.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.products (product_id, category_id, product_name, sku, brand, cost_price, retail_price, added_at, is_active, created_at, updated_at) FROM 'data/processed/products.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.orders (order_id, customer_id, channel_id, promocode_id, order_date, order_status, delivery_city, created_at, updated_at) FROM 'data/processed/orders.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.order_items (order_item_id, order_id, product_id, quantity, unit_price, unit_cost, discount_amount, created_at) FROM 'data/processed/order_items.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.payments (payment_id, order_id, payment_method, payment_status, amount, paid_at, created_at) FROM 'data/processed/payments.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.shipments (shipment_id, order_id, shipping_method, shipment_status, shipped_at, delivered_at, shipping_cost, created_at, updated_at) FROM 'data/processed/shipments.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')
\copy core.returns (return_id, order_item_id, quantity, return_reason, return_status, requested_at, received_at, refund_amount, created_at) FROM 'data/processed/returns.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8')

SELECT setval(pg_get_serial_sequence('core.categories', 'category_id'), COALESCE((SELECT max(category_id) FROM core.categories), 1), true);
SELECT setval(pg_get_serial_sequence('core.marketing_channels', 'channel_id'), COALESCE((SELECT max(channel_id) FROM core.marketing_channels), 1), true);
SELECT setval(pg_get_serial_sequence('core.promocodes', 'promocode_id'), COALESCE((SELECT max(promocode_id) FROM core.promocodes), 1), true);
SELECT setval(pg_get_serial_sequence('core.customers', 'customer_id'), COALESCE((SELECT max(customer_id) FROM core.customers), 1), true);
SELECT setval(pg_get_serial_sequence('core.products', 'product_id'), COALESCE((SELECT max(product_id) FROM core.products), 1), true);
SELECT setval(pg_get_serial_sequence('core.orders', 'order_id'), COALESCE((SELECT max(order_id) FROM core.orders), 1), true);
SELECT setval(pg_get_serial_sequence('core.order_items', 'order_item_id'), COALESCE((SELECT max(order_item_id) FROM core.order_items), 1), true);
SELECT setval(pg_get_serial_sequence('core.payments', 'payment_id'), COALESCE((SELECT max(payment_id) FROM core.payments), 1), true);
SELECT setval(pg_get_serial_sequence('core.shipments', 'shipment_id'), COALESCE((SELECT max(shipment_id) FROM core.shipments), 1), true);
SELECT setval(pg_get_serial_sequence('core.returns', 'return_id'), COALESCE((SELECT max(return_id) FROM core.returns), 1), true);

COMMIT;

