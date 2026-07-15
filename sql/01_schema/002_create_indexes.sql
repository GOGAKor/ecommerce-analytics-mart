BEGIN;

CREATE UNIQUE INDEX IF NOT EXISTS ux_customers_email_lower
    ON core.customers (lower(email));

CREATE UNIQUE INDEX IF NOT EXISTS ux_promocodes_code_upper
    ON core.promocodes (upper(code));

CREATE INDEX IF NOT EXISTS ix_categories_parent_category_id
    ON core.categories (parent_category_id);

CREATE INDEX IF NOT EXISTS ix_products_category_id
    ON core.products (category_id);

CREATE INDEX IF NOT EXISTS ix_orders_customer_id
    ON core.orders (customer_id);

CREATE INDEX IF NOT EXISTS ix_orders_channel_id
    ON core.orders (channel_id);

CREATE INDEX IF NOT EXISTS ix_orders_promocode_id
    ON core.orders (promocode_id);

CREATE INDEX IF NOT EXISTS ix_orders_order_date
    ON core.orders (order_date);

CREATE INDEX IF NOT EXISTS ix_orders_order_status
    ON core.orders (order_status);

CREATE INDEX IF NOT EXISTS ix_order_items_order_id
    ON core.order_items (order_id);

CREATE INDEX IF NOT EXISTS ix_order_items_product_id
    ON core.order_items (product_id);

CREATE INDEX IF NOT EXISTS ix_payments_order_id
    ON core.payments (order_id);

CREATE INDEX IF NOT EXISTS ix_payments_status
    ON core.payments (payment_status);

CREATE INDEX IF NOT EXISTS ix_returns_order_item_id
    ON core.returns (order_item_id);

CREATE INDEX IF NOT EXISTS ix_returns_requested_at
    ON core.returns (requested_at);

CREATE INDEX IF NOT EXISTS ix_returns_status
    ON core.returns (return_status);

COMMIT;

