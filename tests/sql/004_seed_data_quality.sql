\set ON_ERROR_STOP on

DO $$
DECLARE
    peak_orders integer;
    quiet_orders integer;
BEGIN
    IF (SELECT count(*) FROM core.customers) <> 1000 THEN
        RAISE EXCEPTION 'expected 1000 customers';
    END IF;
    IF (SELECT count(*) FROM core.categories) <> 15 THEN
        RAISE EXCEPTION 'expected 15 categories';
    END IF;
    IF (SELECT count(*) FROM core.products) <> 250 THEN
        RAISE EXCEPTION 'expected 250 products';
    END IF;
    IF (SELECT count(*) FROM core.orders) <> 8000 THEN
        RAISE EXCEPTION 'expected 8000 orders';
    END IF;
    IF (SELECT count(*) FROM core.order_items) <> 18000 THEN
        RAISE EXCEPTION 'expected 18000 order items';
    END IF;
    IF (SELECT count(*) FROM core.payments) <> 8400 THEN
        RAISE EXCEPTION 'expected 8400 payments';
    END IF;
    IF (SELECT count(*) FROM core.shipments) <> 7200 THEN
        RAISE EXCEPTION 'expected 7200 shipments';
    END IF;
    IF (SELECT count(*) FROM core.returns) <> 500 THEN
        RAISE EXCEPTION 'expected 500 returns';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM core.orders AS o
        JOIN core.customers AS c USING (customer_id)
        WHERE c.registered_at > o.order_date
    ) THEN
        RAISE EXCEPTION 'customer registration occurs after an order';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM core.shipments
        WHERE delivered_at IS NOT NULL
          AND (shipped_at IS NULL OR delivered_at < shipped_at)
    ) THEN
        RAISE EXCEPTION 'invalid shipment chronology';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM core.returns AS r
        JOIN core.order_items AS oi USING (order_item_id)
        JOIN core.orders AS o USING (order_id)
        WHERE o.order_status NOT IN ('delivered', 'refunded')
    ) THEN
        RAISE EXCEPTION 'return exists for an ineligible order';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM core.orders AS o
        LEFT JOIN core.order_items AS oi USING (order_id)
        LEFT JOIN core.returns AS r
          ON r.order_item_id = oi.order_item_id
         AND r.return_status = 'refunded'
        WHERE o.order_status = 'refunded'
        GROUP BY o.order_id
        HAVING coalesce(sum(r.refund_amount), 0) = 0
    ) THEN
        RAISE EXCEPTION 'refunded order has no completed refund';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM core.payments AS p
        JOIN (
            SELECT
                oi.order_id,
                sum(r.refund_amount) AS completed_refund_amount
            FROM core.order_items AS oi
            JOIN core.returns AS r USING (order_item_id)
            WHERE r.return_status = 'refunded'
            GROUP BY oi.order_id
        ) AS refunds USING (order_id)
        JOIN (
            SELECT order_id, sum(line_total) AS order_total
            FROM core.order_items
            GROUP BY order_id
        ) AS totals USING (order_id)
        WHERE (
            p.payment_status = 'succeeded'
            AND refunds.completed_refund_amount > 0
        ) OR (
            p.payment_status = 'refunded'
            AND refunds.completed_refund_amount <> totals.order_total
        ) OR (
            p.payment_status = 'partially_refunded'
            AND (
                refunds.completed_refund_amount <= 0
                OR refunds.completed_refund_amount >= totals.order_total
            )
        )
    ) THEN
        RAISE EXCEPTION 'payment refund status disagrees with completed returns';
    END IF;

    IF (SELECT count(DISTINCT customer_id) FROM core.orders) >= 8000 THEN
        RAISE EXCEPTION 'dataset does not contain repeat purchases';
    END IF;

    SELECT count(*) INTO peak_orders
    FROM core.orders
    WHERE extract(month FROM order_date) IN (11, 12);

    SELECT count(*) INTO quiet_orders
    FROM core.orders
    WHERE extract(month FROM order_date) IN (2, 3);

    IF peak_orders <= quiet_orders THEN
        RAISE EXCEPTION 'expected November-December seasonality';
    END IF;
END
$$;
