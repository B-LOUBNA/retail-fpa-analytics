# Retail FP&A Analytics on Google Cloud

**FY2026 budget review for an e-commerce retailer: P&L, budget vs actual with price / volume / mix variance analysis, BigQuery ML forecasting and a CFO dashboard.**

🔗 **Live dashboard:** [Looker Studio – FY2026 Budget Review](https://lookerstudio.google.com/reporting/a3b78f03-70b4-46a8-9f62-7ddef5bce1e7)

**Stack:** BigQuery · Dataform (SQLX, assertions) · BigQuery ML (ARIMA_PLUS) · Looker Studio · GitHub · Secret Manager

---

## Key results

| Question from the CFO | Answer |
|---|---|
| Will we beat the FY2026 budget? | **Yes.** Landing at **$3.20M** vs budget **$2.49M** → **+$704k (+28.2%)**. Year-to-date actuals already exceed the full-year budget at the end of November. |
| Why are we above budget (Jan–Nov)? | Budget $2.24M **+ volume $601k + mix $1k − price $73k** = actual $2.77M. Growth is volume-driven; the planned 3% price increase was not applied. |
| Where does the variance come from? | Jeans (+$68k) and Outerwear & Coats (+$58k) lead. Total mix is neutral, but it hides shifts: Fashion Hoodies (−$14k) and Dresses (−$12k) lost share to Shorts, Pants and Sleep & Lounge. |
| Can we trust the forecast? | For **1–3 months, yes** (MAPE 5.2% on backtest). Beyond 6 months, no model captured the H2 2026 acceleration, so the dashboard shows a **3-month rolling forecast** only. |

![Executive summary](docs/dashboard_overview.png)

---

## Scenario

The FP&A team of an e-commerce fashion retailer prepares the **FY2026 budget review** in December 2026:

1. close the P&L for January–November,
2. compare actuals with the budget voted at the end of 2025 and explain the gap,
3. forecast December to estimate the full-year landing,
4. give management a baseline for the FY2027 budget.

**Data:** the public [TheLook e-commerce dataset](https://console.cloud.google.com/marketplace/product/bigquery-public-data/thelook-ecommerce) (`bigquery-public-data.thelook_ecommerce`). It is a synthetic dataset, chosen on purpose: the value of this project is in the FP&A method and the data engineering, which transfer to any real retail data.

---

## Architecture

```mermaid
flowchart LR
    A[bigquery-public-data<br/>thelook_ecommerce] -->|snapshot<br/>closed months, no PII| B[fpa_raw<br/>order_items · products · users]
    B --> C[fpa_staging<br/>stg_* views + assertions]
    C --> D[fpa_marts<br/>fct_order_items · mart_pnl_monthly]
    D --> E[fpa_budget<br/>assumptions · budget_2026]
    D --> F[fpa_ml<br/>ARIMA_PLUS models · backtest · forecast]
    E --> G[fpa_marts<br/>mart_variance_pvm · mart_variance_bridge · mart_outlook]
    F --> G
    G --> H[Looker Studio<br/>CFO dashboard]
```

All transformations after the raw layer are written in **Dataform**, versioned in this repository and run as one dependency graph:

![Dataform graph](docs/dataform_graph.png)

---

## Data engineering

**Raw layer: reproducible snapshots** ([setup/01_raw_snapshots.sql](setup/01_raw_snapshots.sql))
- TheLook is regenerated daily and contains **future-dated orders**, so the public table is not a stable base for a budget. The raw layer is a controlled snapshot, refreshed on purpose.
- **Closed months only**: the current month is excluded, as in any month-end close.
- `order_items` is **partitioned by month** and **clustered** by `product_id, status`. Monthly partitions (~95) instead of daily (~2,800 tiny partitions) to avoid over-partitioning.
- **No personal data**: names, emails, addresses and GPS coordinates are not copied (data minimisation).
- Dataset in the **US** multi-region, the same location as the public data (BigQuery cannot join across regions).

**Data quality** ([setup/03_raw_quality_checks.sql](setup/03_raw_quality_checks.sql))
- Manual checks before modelling: uniqueness, referential integrity, valid prices, cost < price, completeness. All passed except **24 products with no brand** (0.05% of sales), mapped to `'Unknown'`.
- The same rules then became **Dataform assertions** on every model (`uniqueKey`, `nonNull`, `rowConditions`), plus accounting checks:
  - `gross_sales = net_sales + returns` and `gross_margin = net_sales - cogs` on every row,
  - `volume + mix + price = total variance` on every row,
  - [assert_pnl_reconciles](definitions/assertions/assert_pnl_reconciles.sqlx): the monthly P&L must equal the item-level fact table.

**Security:** Dataform pushes to GitHub with a fine-grained token (this repository only, contents read/write, 90 days) stored in **Secret Manager**. The Dataform service account has only BigQuery Job User and Data Editor on the project, and Secret Accessor **on this secret only** (least privilege).

---

## FP&A logic

**Revenue recognition rule** (decided after analysing order statuses)

| Status | Share of items | Treatment |
|---|---|---|
| Shipped, Complete, Processing | 75% | revenue |
| Returned | 10% | revenue, then deducted as returns |
| Cancelled | 15% | **never revenue**, tracked as a cancellation-rate KPI |

`Gross sales − Returns = Net sales − COGS = Gross margin`. The first profile counted cancelled orders as sales; the status analysis corrected a ~15% overstatement.

> Note: strict IFRS 15 would recognise revenue at shipment and exclude *Processing*. In TheLook, statuses are random and not linked to order age, so excluding them would remove 20% of sales artificially. This choice is documented as a known limitation.

**Driver-based budget** ([definitions/budget/](definitions/budget/))
- Budget 2026 = actual 2025 of the same month × assumptions, at month × category × department grain.
- Assumptions live in one table ([budget_assumptions.sqlx](definitions/budget/budget_assumptions.sqlx)): volume +45% (Women) / +35% (Men), price +3%, cost +2%. Changing two rows simulates another scenario.

**Price / volume / mix variance** ([mart_variance_pvm.sqlx](definitions/marts/mart_variance_pvm.sqlx)), for each line *c* (category × department) and month:

| Effect | Formula |
|---|---|
| Volume | (actual units total − budget units total) × budget share of *c* × budget price of *c* |
| Mix | (actual units of *c* − actual units total × budget share of *c*) × budget price of *c* |
| Price | actual sales of *c* − actual units of *c* × budget price of *c* |

A `FULL OUTER JOIN` keeps lines sold without budget and budgeted lines not sold, so the three effects always add up to the total variance.

![Variance analysis](docs/dashboard_variance_detail.png)

---

## Forecasting with BigQuery ML

- Models are created inside the Dataform pipeline (`operations` actions), so they are versioned and retrained with the data.
- **Backtest:** two ARIMA_PLUS models trained on monthly net sales up to December 2025, scored on January–November 2026.

| Model | MAPE 11 months | MAPE 1–3 months | MAPE 7–11 months | 90% interval coverage |
|---|---|---|---|---|
| Linear scale | **17.9%** | 7.5% | 29.1% | 9% |
| Log scale | 23.3% | **5.2%** | 37.2% | **100%** |

![Backtest comparison](docs/backtest_comparison.png)

**Decision:** the log model is used in production because it is the most accurate on short horizons and honest about its uncertainty (the linear model's 90% interval contained the actual value in only 1 month out of 11). No model anticipated the H2 2026 acceleration, which was absent from the history, so the outlook is limited to a **3-month rolling horizon**. A 13-month forecast produced an upper bound of $17M for late 2027: a clear signal not to use it for planning.

---

## Repository structure

```
definitions/
  sources/      sources.js                       declarations of the raw tables
  staging/      stg_order_items, stg_products, stg_users
  marts/        fct_order_items, mart_pnl_monthly, mart_variance_pvm,
                mart_variance_bridge, mart_outlook
  budget/       budget_assumptions, budget_2026
  ml/           arima_backtest_model, arima_backtest_log_model, forecast_backtest,
                arima_final_model, forecast_final
  assertions/   assert_pnl_reconciles
setup/          console scripts: raw snapshots, profiling, data quality, analysis
docs/           screenshots
workflow_settings.yaml
```

## How to reproduce

1. Create a GCP project and run [setup/01_raw_snapshots.sql](setup/01_raw_snapshots.sql) in BigQuery (US location).
2. Create a Dataform repository connected to a fork of this repository, and give its service account BigQuery Job User and Data Editor.
3. Update `defaultProject` in `workflow_settings.yaml` and run all actions.
4. Connect Looker Studio to the `fpa_marts` tables.

**Cost:** the whole project ran within the BigQuery free tier (queries of a few MB). No always-on service is used.

## Limitations

- Synthetic data: prices and costs are fixed per product, so the gross margin is flat (~52%) and the price effect comes from the budget assumption and from product mix within categories.
- The price effect is computed at category level, so it includes mix between products of the same category (for example, Dresses show a positive price effect because customers chose more expensive dresses).
- One product is miscategorised in the source (a card wallet in the *Plus* category). It is left as is and documented.
- Backtest on 11 months only: model comparisons are indicative.

---

**Author:** Loubna Badaoui, Data Engineer · [LinkedIn](https://www.linkedin.com/in/loubna-badaoui/) · [GitHub](https://github.com/B-LOUBNA)
