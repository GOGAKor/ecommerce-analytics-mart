# Power BI build guide

This directory contains both the source-controlled build kit and the desktop-validated report. The delivered artifact is `ecommerce_dashboard.pbix`; five page screenshots are stored in `screenshots/`. The model was refreshed and validated in Power BI Desktop on 2026-07-17.

## Prerequisites

1. Install Power BI Desktop when rebuilding the delivered report.
2. Start and seed PostgreSQL using the commands in the repository `README.md`.
3. Confirm the four views exist in the `mart` schema.
4. Open `ecommerce_analytics.pbids`, select Import mode, and enter the local `analytics` database credentials when prompted. No credentials are stored in Git.

## Load the model

Create four queries named `mart_sales`, `mart_customers`, `mart_products`, and `mart_marketing`. Their exact M definitions are in `power_query/`.

Create a placeholder calculated date table; `apply_model.ps1` replaces its partition with a data-driven calendar that spans the complete years present in sales and marketing facts:

```DAX
Date =
ADDCOLUMNS (
    CALENDAR (DATE(2024, 1, 1), DATE(2026, 12, 31)),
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

With the PBIX open, close other Power BI Desktop windows so the newest local Analysis Services workspace belongs to the target report. From the repository root, apply the reproducible model update:

```powershell
$workspaceRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\Power BI Desktop\AnalysisServicesWorkspaces'
$portFile = Get-ChildItem $workspaceRoot -Recurse -Filter msmdsrv.port.txt |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1
$port = [int](Get-Content -Raw -Encoding Unicode $portFile.FullName)
& .\powerbi\scripts\apply_model.ps1 -Port $port
```

The script creates the KPI table and 34 measures, rebuilds four single-direction relationships, derives purchase cohorts from `first_purchase_date`, adds the cohort columns, expands and marks the Date table, and creates `Date[Is Complete Month]`. A month is complete only when the maximum fact date reaches its month end; otherwise the reporting cutoff is the preceding month end. The cohort grid uses the same cutoff. The script then runs a full refresh and fails if any relationship or measure is not `Ready`. Save the PBIX after the script completes. The manual DAX Query View route remains useful for inspecting `dax/measures.dax`, but it is not the canonical rebuild path.

## Report layout

Build exactly five pages from `docs/dashboard_description.md`:

1. Overview
2. Sales Analysis
3. Products
4. Customers
5. Marketing & Operations

Use a 16:9 canvas, a 24 px outer margin, an 8 px spacing grid, and consistent KPI cards. Synchronize the date, category, city, and channel slicers where the field exists.

Add `Date[Is Complete Month]` to **Filters on all pages** and select only `True`. Do not duplicate it in page-level filters. This keeps boundary facts available in the model while removing an incomplete trailing month from every KPI, chart, matrix, and slicer.

## Desktop validation checklist

The delivered PBIX passed this checklist. Re-run it after changing SQL marts, Power Query, relationships, DAX, theme, or report visuals.

- Refresh completes without Power Query or relationship errors.
- `[Net Revenue]`, `[Orders]`, and `[Gross Profit]` match Q01; `[Average Order Value]` matches `Net Revenue / Orders`. Q01 applies the same last-complete-month cutoff as the report.
- Every visual responds to its intended slicers.
- There are no ambiguous relationships or bidirectional filters.
- Month names sort by month number.
- Percentages and currency use consistent formats.
- Mixed-scale revenue/order visuals use combo charts with orders on the secondary line axis; neither series is flattened by the other's scale.
- Empty states show zero or a clear blank rather than an error.
- The report-level `Is Complete Month = true` filter is present and no visual exposes an incomplete trailing month.
- Capture one screenshot for each of the five pages.

After validation, save the final file as `powerbi/ecommerce_dashboard.pbix`. The current file has five nonempty pages, 30 visuals including five slicers, the registered `E-commerce Analytics` theme, four active business relationships, and 34 error-free measures. The PBIX is a convenience artifact; the SQL, M, DAX, theme, automation script, and documentation remain the reviewable sources.
