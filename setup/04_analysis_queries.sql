-- =====================================================================
-- 04 - Analysis and control queries run on the Dataform outputs
-- =====================================================================

-- Yearly P&L from the fact table: reconciliation & KPI check
SELECT
  EXTRACT(YEAR FROM order_month)                                   AS year,
  ROUND(SUM(gross_sales), 0)                                       AS gross_sales,
  ROUND(SUM(returns), 0)                                           AS returns,
  ROUND(SUM(net_sales), 0)                                         AS net_sales,
  ROUND(SUM(cogs), 0)                                              AS cogs,
  ROUND(SUM(gross_margin), 0)                                      AS gross_margin,
  ROUND(SAFE_DIVIDE(SUM(gross_margin), SUM(net_sales)) * 100, 1)   AS margin_pct,
  ROUND(SAFE_DIVIDE(SUM(returns), SUM(gross_sales)) * 100, 1)      AS return_rate_pct,
  ROUND(SAFE_DIVIDE(SUM(cancelled_sales),
                    SUM(gross_sales) + SUM(cancelled_sales)) * 100, 1) AS cancel_rate_pct
FROM `retail-fpa-analytics.fpa_marts.fct_order_items`
GROUP BY year
ORDER BY year;

-- Budget 2026 at total level
SELECT
  ROUND(SUM(budget_net_sales), 0)                                              AS budget_net_sales_2026,
  ROUND(SUM(budget_gross_margin), 0)                                           AS budget_margin_2026,
  ROUND(SAFE_DIVIDE(SUM(budget_gross_margin), SUM(budget_net_sales)) * 100, 1) AS budget_margin_pct,
  ROUND(SUM(budget_units), 0)                                                  AS budget_units_2026
FROM `retail-fpa-analytics.fpa_budget.budget_2026`;

-- FY2026 YTD (Jan-Nov) variance bridge: budget -> actual
SELECT
  ROUND(SUM(budget_net_sales), 0)      AS budget_ytd,
  ROUND(SUM(volume_effect), 0)         AS volume_effect,
  ROUND(SUM(mix_effect), 0)            AS mix_effect,
  ROUND(SUM(price_effect), 0)          AS price_effect,
  ROUND(SUM(actual_net_sales), 0)      AS actual_ytd,
  ROUND(SUM(net_sales_variance), 0)    AS total_variance,
  ROUND(SUM(gross_margin_variance), 0) AS margin_variance
FROM `retail-fpa-analytics.fpa_marts.mart_variance_pvm`;

-- Forecast model comparison (backtest: trained to Dec 2025, scored Jan-Nov 2026)
SELECT
  model,
  ROUND(AVG(abs_pct_error) * 100, 1)                                                     AS mape_11m,
  ROUND(AVG(IF(month <= '2026-03-01', abs_pct_error, NULL)) * 100, 1)                    AS mape_1_3m,
  ROUND(AVG(IF(month BETWEEN '2026-04-01' AND '2026-06-01', abs_pct_error, NULL)) * 100, 1) AS mape_4_6m,
  ROUND(AVG(IF(month >= '2026-07-01', abs_pct_error, NULL)) * 100, 1)                    AS mape_7_11m,
  ROUND(COUNTIF(within_interval) / COUNT(*) * 100, 0)                                    AS coverage_pct
FROM `retail-fpa-analytics.fpa_ml.forecast_backtest`
GROUP BY model
ORDER BY mape_11m;

-- FY2026 landing: will we beat the budget?
SELECT
  ROUND(SUM(budget_net_sales), 0)                                         AS budget_fy2026,
  ROUND(SUM(actual_net_sales), 0)                                         AS actual_jan_nov,
  ROUND(SUM(IF(data_type = 'Forecast', forecast_net_sales, 0)), 0)        AS forecast_dec,
  ROUND(SUM(outlook_net_sales), 0)                                        AS landing_fy2026,
  ROUND(SUM(outlook_net_sales) - SUM(budget_net_sales), 0)                AS landing_vs_budget,
  ROUND(SAFE_DIVIDE(SUM(outlook_net_sales), SUM(budget_net_sales)) * 100 - 100, 1) AS landing_vs_budget_pct
FROM `retail-fpa-analytics.fpa_marts.mart_outlook`
WHERE EXTRACT(YEAR FROM month) = 2026;
