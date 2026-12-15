-- =====================================================================
-- 02 - Exploratory profiling of the public TheLook dataset
-- Findings that shaped the design:
--   * 26 stable categories, no naming drift
--   * gross margin ~52% every year (fixed prices and costs per product)
--   * strong growth, accelerating in H2 2026
--   * rows dated in the future -> "closed months only" rule
-- =====================================================================

-- Yearly profile: volume, revenue, margin, returns
-- (first pass: cancelled items were still counted in gross sales,
--  corrected after the status analysis in 03_raw_quality_checks.sql)
SELECT
  EXTRACT(YEAR FROM oi.created_at)                            AS year,
  COUNT(DISTINCT oi.order_id)                                 AS nb_orders,
  COUNT(*)                                                    AS nb_items,
  COUNT(DISTINCT p.category)                                  AS nb_categories,
  ROUND(SUM(oi.sale_price), 0)                                AS gross_sales,
  ROUND(SUM(IF(oi.status = 'Returned', oi.sale_price, 0)), 0) AS returns,
  ROUND(SUM(oi.sale_price - p.cost), 0)                       AS gross_margin,
  ROUND(SAFE_DIVIDE(SUM(oi.sale_price - p.cost),
                    SUM(oi.sale_price)) * 100, 1)             AS margin_pct
FROM `bigquery-public-data.thelook_ecommerce.order_items` AS oi
JOIN `bigquery-public-data.thelook_ecommerce.products`    AS p
  ON oi.product_id = p.id
GROUP BY year
ORDER BY year;

-- Monthly profile since 2024: seasonality, average item price, last date
SELECT
  DATE_TRUNC(DATE(created_at), MONTH)  AS month,
  COUNT(DISTINCT order_id)             AS nb_orders,
  COUNT(*)                             AS nb_items,
  ROUND(SUM(sale_price), 0)            AS gross_sales,
  ROUND(AVG(sale_price), 2)            AS avg_item_price,
  MIN(created_at)                      AS first_ts,
  MAX(created_at)                      AS last_ts
FROM `bigquery-public-data.thelook_ecommerce.order_items`
WHERE created_at >= '2024-01-01'
GROUP BY month
ORDER BY month;
