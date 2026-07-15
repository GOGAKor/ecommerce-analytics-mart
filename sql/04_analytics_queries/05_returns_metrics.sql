\set ON_ERROR_STOP on

-- Q33: What is the overall financial and unit impact of completed returns?
-- Grain: one portfolio-level row; return amounts are already safely aggregated by order item in the mart.
SELECT
    SUM(sold_quantity) AS sold_items,
    SUM(returned_quantity) AS returned_items,
    ROUND(SUM(return_amount), 2) AS refunded_amount,
    ROUND(100.0 * SUM(returned_quantity) / NULLIF(SUM(sold_quantity), 0), 2) AS unit_return_rate_pct,
    ROUND(100.0 * SUM(return_amount) / NULLIF(SUM(sales_revenue), 0), 2) AS revenue_return_rate_pct
FROM mart.mart_sales
WHERE is_recognized_sale;

-- Q34: Which products account for the greatest completed-return exposure?
-- Grain: one product with at least one returned unit.
SELECT
    product_id,
    sku,
    product_name,
    category_name,
    SUM(sold_quantity) AS sold_items,
    SUM(returned_quantity) AS returned_items,
    ROUND(SUM(return_amount), 2) AS refunded_amount,
    ROUND(100.0 * SUM(returned_quantity) / NULLIF(SUM(sold_quantity), 0), 2) AS unit_return_rate_pct
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY product_id, sku, product_name, category_name
HAVING SUM(returned_quantity) > 0
ORDER BY refunded_amount DESC, product_id;

-- Q35: Which categories combine high return rates with high refunded value?
-- Grain: one current product category.
SELECT
    category_id,
    category_name,
    SUM(sold_quantity) AS sold_items,
    SUM(returned_quantity) AS returned_items,
    ROUND(SUM(return_amount), 2) AS refunded_amount,
    ROUND(100.0 * SUM(returned_quantity) / NULLIF(SUM(sold_quantity), 0), 2) AS unit_return_rate_pct
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY category_id, category_name
ORDER BY unit_return_rate_pct DESC NULLS LAST, category_id;

-- Q36: Which original sales cohorts produce the greatest completed-return exposure?
-- Grain: one calendar month based on the original order month, suitable for sales reconciliation.
SELECT
    month_start,
    SUM(sold_quantity) AS sold_items,
    SUM(returned_quantity) AS returned_items,
    ROUND(SUM(return_amount), 2) AS refunded_amount,
    ROUND(100.0 * SUM(returned_quantity) / NULLIF(SUM(sold_quantity), 0), 2) AS unit_return_rate_pct
FROM mart.mart_sales
WHERE is_recognized_sale
GROUP BY month_start
ORDER BY month_start;

-- Q37: Which products cross a material return-risk threshold?
-- Grain: one product with at least 20 sold units and a return rate of 10% or more.
WITH product_returns AS (
    SELECT
        product_id,
        sku,
        product_name,
        SUM(sold_quantity) AS sold_items,
        SUM(returned_quantity) AS returned_items,
        SUM(return_amount) AS refunded_amount
    FROM mart.mart_sales
    WHERE is_recognized_sale
    GROUP BY product_id, sku, product_name
)
SELECT
    product_id,
    sku,
    product_name,
    sold_items,
    returned_items,
    ROUND(refunded_amount, 2) AS refunded_amount,
    ROUND(100.0 * returned_items / NULLIF(sold_items, 0), 2) AS unit_return_rate_pct
FROM product_returns
WHERE sold_items >= 20
  AND 100.0 * returned_items / NULLIF(sold_items, 0) >= 10
ORDER BY unit_return_rate_pct DESC, refunded_amount DESC, product_id;
