\set ON_ERROR_STOP on

DO $$
DECLARE
    core_items bigint;
    sales_items bigint;
    core_customers bigint;
    mart_customers bigint;
    core_products bigint;
    mart_products bigint;
    core_orders bigint;
    marketing_orders bigint;
    total_sales_revenue numeric;
    customer_revenue numeric;
    product_revenue numeric;
    marketing_revenue numeric;
BEGIN
    SELECT count(*) INTO core_items FROM core.order_items;
    SELECT count(*) INTO sales_items FROM mart.mart_sales;
    IF core_items <> sales_items THEN
        RAISE EXCEPTION 'mart_sales grain mismatch: core %, mart %', core_items, sales_items;
    END IF;

    SELECT count(*) INTO core_customers FROM core.customers;
    SELECT count(*) INTO mart_customers FROM mart.mart_customers;
    IF core_customers <> mart_customers THEN
        RAISE EXCEPTION 'mart_customers row count mismatch';
    END IF;

    SELECT count(*) INTO core_products FROM core.products;
    SELECT count(*) INTO mart_products FROM mart.mart_products;
    IF core_products <> mart_products THEN
        RAISE EXCEPTION 'mart_products row count mismatch';
    END IF;

    SELECT count(*) INTO core_orders FROM core.orders;
    SELECT coalesce(sum(created_orders), 0)
    INTO marketing_orders
    FROM mart.mart_marketing;
    IF core_orders <> marketing_orders THEN
        RAISE EXCEPTION 'mart_marketing order count mismatch: core %, mart %',
            core_orders, marketing_orders;
    END IF;

    SELECT coalesce(sum(net_revenue), 0)
    INTO total_sales_revenue
    FROM mart.mart_sales;
    SELECT coalesce(sum(lifetime_net_revenue), 0) INTO customer_revenue FROM mart.mart_customers;
    SELECT coalesce(sum(net_revenue), 0) INTO product_revenue FROM mart.mart_products;
    SELECT coalesce(sum(net_revenue), 0) INTO marketing_revenue FROM mart.mart_marketing;

    IF total_sales_revenue <> customer_revenue
       OR total_sales_revenue <> product_revenue
       OR total_sales_revenue <> marketing_revenue THEN
        RAISE EXCEPTION 'net revenue does not reconcile across marts';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM mart.mart_sales AS s
        WHERE s.net_revenue <> s.sales_revenue - s.return_amount
           OR s.gross_profit <> s.net_revenue - s.net_cost
    ) THEN
        RAISE EXCEPTION 'sales mart arithmetic contract failed';
    END IF;

    IF EXISTS (
        SELECT 1 FROM mart.mart_sales
        WHERE order_status = 'cancelled'
          AND (gross_revenue <> 0 OR net_revenue <> 0 OR gross_profit <> 0)
    ) THEN
        RAISE EXCEPTION 'cancelled order contributes financial value';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM mart.mart_products
        WHERE return_rate_pct NOT BETWEEN 0 AND 100
           OR gross_margin_pct NOT BETWEEN -1000 AND 100
    ) THEN
        RAISE EXCEPTION 'product rate outside expected range';
    END IF;
END
$$;
