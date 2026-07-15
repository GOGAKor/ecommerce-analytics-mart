\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
    customer_id_value bigint;
    category_id_value bigint;
    product_id_value bigint;
    channel_id_value bigint;
    promocode_id_value bigint;
    order_id_value bigint;
    order_item_id_value bigint;
BEGIN
    INSERT INTO core.customers (first_name, last_name, email, city, region)
    VALUES ('Invariant', 'Test', 'invariant.test@example.com', 'Moscow', 'Moscow')
    RETURNING customer_id INTO customer_id_value;

    INSERT INTO core.categories (category_name)
    VALUES ('Invariant test category')
    RETURNING category_id INTO category_id_value;

    BEGIN
        UPDATE core.categories
        SET parent_category_id = category_id_value
        WHERE category_id = category_id_value;
        RAISE EXCEPTION 'self-referencing category was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    INSERT INTO core.products (category_id, product_name, sku, cost_price, retail_price)
    VALUES (category_id_value, 'Invariant test product', 'INVARIANT-001', 70.00, 100.00)
    RETURNING product_id INTO product_id_value;

    INSERT INTO core.marketing_channels (channel_name, channel_type)
    VALUES ('Invariant test channel', 'organic')
    RETURNING channel_id INTO channel_id_value;

    INSERT INTO core.promocodes (code, discount_type, discount_value, valid_from, valid_to)
    VALUES ('INVARIANT10', 'percentage', 10, now() - interval '1 day', now() + interval '1 day')
    RETURNING promocode_id INTO promocode_id_value;

    INSERT INTO core.orders (
        customer_id,
        channel_id,
        promocode_id,
        order_status,
        delivery_city
    )
    VALUES (
        customer_id_value,
        channel_id_value,
        promocode_id_value,
        'paid',
        'Moscow'
    )
    RETURNING order_id INTO order_id_value;

    BEGIN
        DELETE FROM core.marketing_channels WHERE channel_id = channel_id_value;
        RAISE EXCEPTION 'historical marketing channel was deleted';
    EXCEPTION
        WHEN foreign_key_violation THEN NULL;
    END;

    BEGIN
        DELETE FROM core.promocodes WHERE promocode_id = promocode_id_value;
        RAISE EXCEPTION 'historical promocode was deleted';
    EXCEPTION
        WHEN foreign_key_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.order_items (order_id, product_id, quantity, unit_price, unit_cost)
        VALUES (order_id_value, product_id_value, 0, 100.00, 70.00);
        RAISE EXCEPTION 'zero order quantity was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    INSERT INTO core.order_items (order_id, product_id, quantity, unit_price, unit_cost)
    VALUES (order_id_value, product_id_value, 2, 100.00, 70.00)
    RETURNING order_item_id INTO order_item_id_value;

    BEGIN
        INSERT INTO core.payments (
            order_id,
            payment_method,
            payment_status,
            amount
        )
        VALUES (order_id_value, 'card', 'succeeded', 200.00);
        RAISE EXCEPTION 'successful payment without paid_at was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.shipments (
            order_id,
            shipping_method,
            shipment_status,
            shipping_cost
        )
        VALUES (order_id_value, 'courier', 'delivered', 10.00);
        RAISE EXCEPTION 'delivered shipment without timestamps was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.shipments (
            order_id,
            shipping_method,
            shipment_status,
            delivered_at,
            shipping_cost
        )
        VALUES (order_id_value, 'courier', 'delivered', now(), 10.00);
        RAISE EXCEPTION 'delivery without shipment timestamp was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.returns (
            order_item_id,
            quantity,
            return_reason,
            return_status,
            refund_amount
        )
        VALUES (order_item_id_value, 1, 'damaged', 'refunded', 50.00);
        RAISE EXCEPTION 'refunded return without received_at was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.returns (
            order_item_id,
            quantity,
            return_reason,
            return_status,
            refund_amount
        )
        VALUES (order_item_id_value, 3, 'damaged', 'approved', 200.00);
        RAISE EXCEPTION 'single return above purchased quantity was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    INSERT INTO core.returns (
        order_item_id,
        quantity,
        return_reason,
        return_status,
        refund_amount
    )
    VALUES (order_item_id_value, 1, 'damaged', 'approved', 100.00);

    BEGIN
        INSERT INTO core.returns (
            order_item_id,
            quantity,
            return_reason,
            return_status,
            refund_amount
        )
        VALUES (order_item_id_value, 2, 'damaged', 'approved', 100.00);
        RAISE EXCEPTION 'cumulative return quantity above purchase was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.returns (
            order_item_id,
            quantity,
            return_reason,
            return_status,
            refund_amount
        )
        VALUES (order_item_id_value, 1, 'damaged', 'approved', 101.00);
        RAISE EXCEPTION 'cumulative refund above line total was accepted';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;

    INSERT INTO core.returns (
        order_item_id,
        quantity,
        return_reason,
        return_status,
        refund_amount
    )
    VALUES (order_item_id_value, 1, 'damaged', 'approved', 100.00);

    BEGIN
        UPDATE core.order_items
        SET quantity = 1
        WHERE order_item_id = order_item_id_value;
        RAISE EXCEPTION 'returned order item was repriced below its returns';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;
END
$$;

ROLLBACK;
