\set ON_ERROR_STOP on

-- Q19: How is the product portfolio distributed across ABC revenue classes?
-- Grain: one ABC class from the product mart's deterministic cumulative revenue analysis.
SELECT
    abc_class,
    COUNT(*) AS products,
    SUM(sold_quantity) AS sold_items,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(100.0 * SUM(net_revenue) / NULLIF(SUM(SUM(net_revenue)) OVER (), 0), 2) AS revenue_share_pct
FROM mart.mart_products
GROUP BY abc_class
ORDER BY abc_class;

-- Q20: Which products create or destroy the most gross profit?
-- Grain: one product, including products with no sales.
SELECT
    product_id,
    sku,
    product_name,
    brand,
    category_name,
    ROUND(net_revenue, 2) AS net_revenue,
    ROUND(gross_profit, 2) AS gross_profit,
    ROUND(gross_margin_pct, 2) AS gross_margin_pct
FROM mart.mart_products
ORDER BY gross_profit DESC, product_id;

-- Q21: Which sufficiently sold products have the highest unit return rate?
-- Grain: one product with at least ten sold units to reduce small-sample noise.
SELECT
    product_id,
    sku,
    product_name,
    sold_quantity,
    returned_quantity,
    ROUND(100.0 * returned_quantity / NULLIF(sold_quantity, 0), 2) AS return_rate_pct
FROM mart.mart_products
WHERE sold_quantity >= 10
ORDER BY return_rate_pct DESC NULLS LAST, sold_quantity DESC, product_id;

-- Q22: Which products are slow-moving as of the deterministic mart analysis date?
-- Grain: one slow-moving product.
SELECT
    product_id,
    sku,
    product_name,
    category_name,
    is_active,
    last_sale_date,
    quantity_last_90_days,
    ROUND(net_revenue, 2) AS lifetime_net_revenue
FROM mart.mart_products
WHERE is_slow_moving
ORDER BY quantity_last_90_days, last_sale_date NULLS FIRST, product_id;

-- Q23: Which categories balance volume, revenue, margin, and return risk best?
-- Grain: one current product category.
SELECT
    category_id,
    category_name,
    COUNT(*) AS catalog_products,
    SUM(sold_quantity) AS sold_items,
    SUM(returned_quantity) AS returned_items,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(gross_profit), 2) AS gross_profit,
    ROUND(100.0 * SUM(returned_quantity) / NULLIF(SUM(sold_quantity), 0), 2) AS return_rate_pct
FROM mart.mart_products
GROUP BY category_id, category_name
ORDER BY net_revenue DESC, category_id;

-- Q24: Which brands have broad demand rather than relying on a single product?
-- Grain: one current product brand.
SELECT
    brand,
    COUNT(*) AS catalog_products,
    COUNT(*) FILTER (WHERE recognized_order_count > 0) AS selling_products,
    SUM(purchasing_customer_count) AS product_customer_contacts,
    ROUND(SUM(net_revenue), 2) AS net_revenue,
    ROUND(SUM(gross_profit), 2) AS gross_profit
FROM mart.mart_products
GROUP BY brand
ORDER BY net_revenue DESC, brand;

-- Q25: What share of revenue is produced by the top 20% of products?
-- Grain: one portfolio-level row; NTILE creates deterministic revenue quintiles.
WITH product_quintiles AS (
    SELECT
        product_id,
        net_revenue,
        NTILE(5) OVER (ORDER BY net_revenue DESC, product_id) AS revenue_quintile
    FROM mart.mart_products
)
SELECT
    ROUND(SUM(net_revenue) FILTER (WHERE revenue_quintile = 1), 2) AS top_20_pct_revenue,
    ROUND(SUM(net_revenue), 2) AS all_product_revenue,
    ROUND(
        100.0 * SUM(net_revenue) FILTER (WHERE revenue_quintile = 1)
        / NULLIF(SUM(net_revenue), 0),
        2
    ) AS top_20_pct_revenue_contribution
FROM product_quintiles;

-- Q26: Which products rank highest within their own category?
-- Grain: one product with both portfolio and within-category revenue ranks.
SELECT
    product_id,
    sku,
    product_name,
    category_name,
    ROUND(net_revenue, 2) AS net_revenue,
    RANK() OVER (ORDER BY net_revenue DESC) AS portfolio_revenue_rank,
    RANK() OVER (
        PARTITION BY category_id
        ORDER BY net_revenue DESC
    ) AS category_revenue_rank
FROM mart.mart_products
ORDER BY portfolio_revenue_rank, product_id;
