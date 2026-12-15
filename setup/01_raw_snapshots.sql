-- =====================================================================
-- 01 - Raw layer: reproducible snapshots of the public TheLook dataset
-- Run once in the BigQuery console (project: retail-fpa-analytics).
-- Re-run to refresh the snapshot in a controlled way.
-- Location: US (same as bigquery-public-data, cross-region joins fail).
-- =====================================================================

CREATE SCHEMA IF NOT EXISTS `retail-fpa-analytics.fpa_raw`
OPTIONS (location = 'US');

-- Order items: closed months only, partitioned by month, clustered.
-- Why a snapshot: TheLook is regenerated daily and contains future-dated
-- rows, so querying the public table directly is not reproducible.
CREATE OR REPLACE TABLE `retail-fpa-analytics.fpa_raw.order_items`
PARTITION BY TIMESTAMP_TRUNC(created_at, MONTH)
CLUSTER BY product_id, status
OPTIONS (
  description = 'Snapshot of thelook_ecommerce.order_items - closed months only'
)
AS
SELECT
  *,
  CURRENT_TIMESTAMP() AS _snapshot_at
FROM `bigquery-public-data.thelook_ecommerce.order_items`
WHERE created_at < TIMESTAMP(DATE_TRUNC(CURRENT_DATE(), MONTH));

-- Products dimension: category, brand, department, cost, list price.
-- Small reference table: no partitioning needed.
CREATE OR REPLACE TABLE `retail-fpa-analytics.fpa_raw.products`
OPTIONS (description = 'Snapshot of thelook_ecommerce.products')
AS
SELECT
  *,
  CURRENT_TIMESTAMP() AS _snapshot_at
FROM `bigquery-public-data.thelook_ecommerce.products`;

-- Users dimension: personal data (PII) deliberately excluded
-- (data minimisation: no name, email, street address or GPS coordinates).
CREATE OR REPLACE TABLE `retail-fpa-analytics.fpa_raw.users`
OPTIONS (description = 'Snapshot of thelook_ecommerce.users - PII excluded')
AS
SELECT
  id,
  age,
  gender,
  state,
  city,
  country,
  traffic_source,
  created_at,
  CURRENT_TIMESTAMP() AS _snapshot_at
FROM `bigquery-public-data.thelook_ecommerce.users`;

-- Check partitions (metadata query, free)
SELECT partition_id, total_rows
FROM `retail-fpa-analytics.fpa_raw.INFORMATION_SCHEMA.PARTITIONS`
WHERE table_name = 'order_items'
ORDER BY partition_id DESC;
