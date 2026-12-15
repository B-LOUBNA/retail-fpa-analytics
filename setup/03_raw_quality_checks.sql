-- =====================================================================
-- 03 - Data quality checks on the raw layer (manual, before modelling)
-- These checks were then automated as Dataform assertions.
-- Result: all checks = 0, except 24 products with a NULL brand
-- (~5.5 k$ of sales, 0.05%) -> brand = 'Unknown' in staging.
-- =====================================================================

-- Each column should return 0 (except total_items)
SELECT
  (SELECT COUNT(*) FROM `retail-fpa-analytics.fpa_raw.order_items`)            AS total_items,

  -- 1. Uniqueness: one row per order item id
  (SELECT COUNT(*) - COUNT(DISTINCT id)
     FROM `retail-fpa-analytics.fpa_raw.order_items`)                          AS duplicate_item_ids,

  -- 2. Referential integrity: every sold product exists in products
  (SELECT COUNTIF(p.id IS NULL)
     FROM `retail-fpa-analytics.fpa_raw.order_items` oi
     LEFT JOIN `retail-fpa-analytics.fpa_raw.products` p ON oi.product_id = p.id) AS orphan_products,

  -- 3. Referential integrity: every buyer exists in users
  (SELECT COUNTIF(u.id IS NULL)
     FROM `retail-fpa-analytics.fpa_raw.order_items` oi
     LEFT JOIN `retail-fpa-analytics.fpa_raw.users` u ON oi.user_id = u.id)    AS orphan_users,

  -- 4. Validity: no missing or non-positive sale price
  (SELECT COUNTIF(sale_price IS NULL OR sale_price <= 0)
     FROM `retail-fpa-analytics.fpa_raw.order_items`)                          AS invalid_sale_prices,

  -- 5. Business rule: cost must be lower than list price
  (SELECT COUNTIF(cost >= retail_price)
     FROM `retail-fpa-analytics.fpa_raw.products`)                             AS cost_above_price,

  -- 6. Completeness: products need a category and a brand
  (SELECT COUNTIF(category IS NULL OR brand IS NULL)
     FROM `retail-fpa-analytics.fpa_raw.products`)                             AS products_missing_attributes;

-- Status distribution -> drives the revenue recognition rule:
-- gross sales = all statuses except Cancelled; returns = Returned;
-- net sales = gross sales - returns; cancellation rate tracked as a KPI.
SELECT
  status,
  COUNT(*)                                         AS nb_items,
  ROUND(COUNT(*) * 100 / SUM(COUNT(*)) OVER (), 1) AS pct_items,
  ROUND(SUM(sale_price), 0)                        AS sales
FROM `retail-fpa-analytics.fpa_raw.order_items`
GROUP BY status
ORDER BY nb_items DESC;

-- Products with a missing brand: what is missing and does it matter?
SELECT
  p.id,
  p.name,
  p.category,
  p.brand,
  p.department,
  COUNT(oi.id)                 AS items_sold,
  ROUND(SUM(oi.sale_price), 0) AS sales
FROM `retail-fpa-analytics.fpa_raw.products` p
LEFT JOIN `retail-fpa-analytics.fpa_raw.order_items` oi
  ON oi.product_id = p.id
WHERE p.category IS NULL OR p.brand IS NULL
GROUP BY p.id, p.name, p.category, p.brand, p.department
ORDER BY items_sold DESC;
