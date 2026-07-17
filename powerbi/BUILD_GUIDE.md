# Power BI build guide

This directory is a source-controlled build kit for the dashboard. It is **not visually validated** because Power BI Desktop is not installed in the current environment. Do not present a `.pbix` or screenshots as complete until the validation checklist below has passed.

## Prerequisites

1. Install Power BI Desktop.
2. Start and seed PostgreSQL using the commands in the repository `README.md`.
3. Confirm the four views exist in the `mart` schema.
4. Open `ecommerce_analytics.pbids`, select Import mode, and enter the local `analytics` database credentials when prompted. No credentials are stored in Git.

## Load the model

Create four queries named `mart_sales`, `mart_customers`, `mart_products`, and `mart_marketing`. Their exact M definitions are in `power_query/`.

Create a calculated date table:

```DAX
Date =
ADDCOLUMNS (
    CALENDAR (DATE(2024, 1, 1), DATE(2025, 12, 31)),
    "Year", YEAR([Date]),
    "Month Number", MONTH([Date]),
    "Month", FORMAT([Date], "YYYY-MM"),
    "Quarter", "Q" & FORMAT([Date], "Q")
)
```

Mark it as the date table and add these one-to-many relationships with single-direction filtering:

- `Date[Date]` → `mart_sales[order_date]`;
- `Date[Date]` → `mart_marketing[month_start]` (active; marketing data is stored at month-start grain);
- `mart_customers[customer_id]` → `mart_sales[customer_id]`;
- `mart_products[product_id]` → `mart_sales[product_id]`.

Create an empty `Measures` table. Open **DAX Query View**, paste the complete contents of `dax/measures.dax`, and choose **Update model with changes** to add the 34 query-scoped `DEFINE MEASURE` expressions to the model. Merely running the query does not persist them. The final three measures use the `cohort_month`, `activity_month`, and `cohort_age_months` calculated columns created by `scripts/apply_model.ps1`. This workflow follows Microsoft's [DAX Query View model-update flow](https://learn.microsoft.com/en-us/power-bi/transform-model/dax-query-view). Apply `theme/ecommerce_theme.json` after the measures appear in Model view.

## Report layout

Build exactly five pages from `docs/dashboard_description.md`:

1. Overview
2. Sales Analysis
3. Products
4. Customers
5. Marketing & Operations

Use a 16:9 canvas, a 24 px outer margin, an 8 px spacing grid, and consistent KPI cards. Synchronize the date, category, city, and channel slicers where the field exists.

## Desktop validation checklist

- Refresh completes without Power Query or relationship errors.
- `[Net Revenue]`, `[Orders]`, `[Average Order Value]`, and `[Gross Profit]` match SQL reconciliation results.
- Every visual responds to its intended slicers.
- There are no ambiguous relationships or bidirectional filters.
- Month names sort by month number.
- Percentages and currency use consistent formats.
- Empty states show zero or a clear blank rather than an error.
- Capture one screenshot for each of the five pages.

After validation, save the final file as `powerbi/ecommerce_dashboard.pbix`. The PBIX is a convenience artifact; the SQL, M, DAX, theme, and documentation remain the reviewable sources.
