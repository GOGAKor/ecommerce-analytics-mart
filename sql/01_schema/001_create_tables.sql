BEGIN;

CREATE SCHEMA IF NOT EXISTS core;

CREATE TABLE IF NOT EXISTS core.customers (
    customer_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name varchar(100) NOT NULL CHECK (btrim(first_name) <> ''),
    last_name varchar(100) NOT NULL CHECK (btrim(last_name) <> ''),
    email varchar(320) NOT NULL CHECK (position('@' IN email) > 1),
    city varchar(120) NOT NULL CHECK (btrim(city) <> ''),
    region varchar(120) NOT NULL CHECK (btrim(region) <> ''),
    birth_date date,
    gender varchar(20) CHECK (gender IN ('female', 'male', 'non_binary', 'not_specified')),
    registered_at timestamptz NOT NULL DEFAULT current_timestamp,
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    updated_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.categories (
    category_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_category_id bigint REFERENCES core.categories(category_id) ON DELETE SET NULL,
    category_name varchar(150) NOT NULL UNIQUE CHECK (btrim(category_name) <> ''),
    created_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.products (
    product_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_id bigint NOT NULL REFERENCES core.categories(category_id) ON DELETE RESTRICT,
    product_name varchar(200) NOT NULL CHECK (btrim(product_name) <> ''),
    sku varchar(64) NOT NULL UNIQUE CHECK (btrim(sku) <> ''),
    brand varchar(120),
    cost_price numeric(14,2) NOT NULL CHECK (cost_price >= 0),
    retail_price numeric(14,2) NOT NULL CHECK (retail_price >= 0),
    added_at timestamptz NOT NULL DEFAULT current_timestamp,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    updated_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.marketing_channels (
    channel_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    channel_name varchar(100) NOT NULL UNIQUE CHECK (btrim(channel_name) <> ''),
    channel_type varchar(30) NOT NULL CHECK (
        channel_type IN ('organic', 'paid_search', 'paid_social', 'email', 'affiliate', 'referral', 'direct', 'marketplace')
    ),
    created_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.promocodes (
    promocode_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code varchar(50) NOT NULL CHECK (btrim(code) <> ''),
    discount_type varchar(20) NOT NULL CHECK (discount_type IN ('percentage', 'fixed')),
    discount_value numeric(14,2) NOT NULL CHECK (discount_value >= 0),
    valid_from timestamptz NOT NULL,
    valid_to timestamptz NOT NULL,
    is_active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    CONSTRAINT promocodes_valid_period CHECK (valid_to > valid_from),
    CONSTRAINT promocodes_percentage_range CHECK (
        discount_type <> 'percentage' OR discount_value BETWEEN 0 AND 100
    )
);

CREATE TABLE IF NOT EXISTS core.orders (
    order_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id bigint NOT NULL REFERENCES core.customers(customer_id) ON DELETE RESTRICT,
    channel_id bigint REFERENCES core.marketing_channels(channel_id) ON DELETE SET NULL,
    promocode_id bigint REFERENCES core.promocodes(promocode_id) ON DELETE SET NULL,
    order_date timestamptz NOT NULL DEFAULT current_timestamp,
    order_status varchar(30) NOT NULL DEFAULT 'new' CHECK (
        order_status IN ('new', 'pending_payment', 'paid', 'processing', 'shipped', 'delivered', 'cancelled', 'refunded')
    ),
    delivery_city varchar(120) NOT NULL CHECK (btrim(delivery_city) <> ''),
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    updated_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.order_items (
    order_item_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES core.orders(order_id) ON DELETE CASCADE,
    product_id bigint NOT NULL REFERENCES core.products(product_id) ON DELETE RESTRICT,
    quantity integer NOT NULL CHECK (quantity > 0),
    unit_price numeric(14,2) NOT NULL CHECK (unit_price >= 0),
    discount_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (
        discount_amount >= 0 AND discount_amount <= quantity * unit_price
    ),
    line_total numeric(14,2) GENERATED ALWAYS AS (
        round((quantity * unit_price) - discount_amount, 2)
    ) STORED,
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    UNIQUE (order_id, product_id)
);

CREATE TABLE IF NOT EXISTS core.payments (
    payment_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL REFERENCES core.orders(order_id) ON DELETE RESTRICT,
    payment_method varchar(30) NOT NULL CHECK (
        payment_method IN ('card', 'bank_transfer', 'cash_on_delivery', 'digital_wallet', 'gift_card')
    ),
    payment_status varchar(30) NOT NULL CHECK (
        payment_status IN ('pending', 'succeeded', 'failed', 'cancelled', 'refunded', 'partially_refunded')
    ),
    amount numeric(14,2) NOT NULL CHECK (amount > 0),
    paid_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT current_timestamp
);

CREATE TABLE IF NOT EXISTS core.shipments (
    shipment_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id bigint NOT NULL UNIQUE REFERENCES core.orders(order_id) ON DELETE RESTRICT,
    shipping_method varchar(30) NOT NULL CHECK (
        shipping_method IN ('courier', 'pickup_point', 'postal', 'express')
    ),
    shipment_status varchar(30) NOT NULL DEFAULT 'pending' CHECK (
        shipment_status IN ('pending', 'packed', 'shipped', 'in_transit', 'delivered', 'lost', 'returned')
    ),
    shipped_at timestamptz,
    delivered_at timestamptz,
    shipping_cost numeric(14,2) NOT NULL DEFAULT 0 CHECK (shipping_cost >= 0),
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    updated_at timestamptz NOT NULL DEFAULT current_timestamp,
    CONSTRAINT shipments_delivery_sequence CHECK (
        delivered_at IS NULL OR shipped_at IS NULL OR delivered_at >= shipped_at
    )
);

CREATE TABLE IF NOT EXISTS core.returns (
    return_id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_item_id bigint NOT NULL REFERENCES core.order_items(order_item_id) ON DELETE RESTRICT,
    quantity integer NOT NULL CHECK (quantity > 0),
    return_reason varchar(30) NOT NULL CHECK (
        return_reason IN ('damaged', 'wrong_item', 'not_as_described', 'size_or_fit', 'changed_mind', 'other')
    ),
    return_status varchar(30) NOT NULL DEFAULT 'requested' CHECK (
        return_status IN ('requested', 'approved', 'rejected', 'received', 'refunded')
    ),
    requested_at timestamptz NOT NULL DEFAULT current_timestamp,
    received_at timestamptz,
    refund_amount numeric(14,2) NOT NULL DEFAULT 0 CHECK (refund_amount >= 0),
    created_at timestamptz NOT NULL DEFAULT current_timestamp,
    CONSTRAINT returns_received_after_request CHECK (
        received_at IS NULL OR received_at >= requested_at
    )
);

COMMENT ON SCHEMA core IS 'Normalized operational data for the e-commerce analytics project';
COMMENT ON TABLE core.order_items IS 'Order line facts with the sale price captured at purchase time';
COMMENT ON COLUMN core.order_items.line_total IS 'Quantity multiplied by unit price, less the line discount';
COMMENT ON TABLE core.returns IS 'Returns reference an order line so only purchased products can be returned';

COMMIT;

