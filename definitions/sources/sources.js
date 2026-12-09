// Raw snapshots created manually in BigQuery (fpa_raw layer)
declare({
  database: "retail-fpa-analytics",
  schema: "fpa_raw",
  name: "order_items",
  description: "Order item facts - closed months only, partitioned by month"
});

declare({
  database: "retail-fpa-analytics",
  schema: "fpa_raw",
  name: "products",
  description: "Product dimension: category, brand, department, cost, list price"
});

declare({
  database: "retail-fpa-analytics",
  schema: "fpa_raw",
  name: "users",
  description: "Customer dimension - PII excluded"
});