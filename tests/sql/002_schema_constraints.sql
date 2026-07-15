\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
    valid_customer_id bigint;
BEGIN
    BEGIN
        INSERT INTO core.customers (first_name, last_name, email, city, region)
        VALUES ('Duplicate', 'Email', 'Case@Test.Example', 'Moscow', 'Moscow');
        INSERT INTO core.customers (first_name, last_name, email, city, region)
        VALUES ('Duplicate', 'Email', 'case@test.example', 'Moscow', 'Moscow');
        RAISE EXCEPTION 'case-insensitive email uniqueness was not enforced';
    EXCEPTION
        WHEN unique_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO core.orders (customer_id, order_status, delivery_city)
        VALUES (-1, 'new', 'Moscow');
        RAISE EXCEPTION 'orders.customer_id foreign key was not enforced';
    EXCEPTION
        WHEN foreign_key_violation THEN NULL;
    END;

    INSERT INTO core.customers (first_name, last_name, email, city, region)
    VALUES ('Status', 'Probe', 'status.probe@test.example', 'Moscow', 'Moscow')
    RETURNING customer_id INTO valid_customer_id;

    BEGIN
        INSERT INTO core.orders (customer_id, order_status, delivery_city)
        VALUES (valid_customer_id, 'unknown_status', 'Moscow');
        RAISE EXCEPTION 'order status constraint was not enforced';
    EXCEPTION
        WHEN check_violation THEN NULL;
    END;
END
$$;

ROLLBACK;
