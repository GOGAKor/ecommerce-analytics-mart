param(
    [Parameter(Mandatory = $true)]
    [int]$Port,

    [string]$MeasuresPath = ''
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ([string]::IsNullOrWhiteSpace($MeasuresPath)) {
    $MeasuresPath = Join-Path $PSScriptRoot '..\dax\measures.dax'
}

$powerBiBin = 'C:\Program Files\Microsoft Power BI Desktop\bin'
$tabularDll = Join-Path $powerBiBin 'Microsoft.PowerBI.Tabular.dll'

if (-not (Test-Path -LiteralPath $tabularDll)) {
    throw "Power BI Tabular library was not found: $tabularDll"
}

if (-not (Test-Path -LiteralPath $MeasuresPath)) {
    throw "Measures file was not found: $MeasuresPath"
}

[Reflection.Assembly]::LoadFrom($tabularDll) | Out-Null

function Get-RequiredTable {
    param(
        [Microsoft.AnalysisServices.Tabular.Model]$Model,
        [string]$Name
    )

    $table = $Model.Tables.Find($Name)
    if ($null -eq $table) {
        throw "Required table '$Name' was not found in the Power BI model."
    }
    return $table
}

function Add-SingleColumnRelationship {
    param(
        [Microsoft.AnalysisServices.Tabular.Model]$Model,
        [string]$Name,
        [Microsoft.AnalysisServices.Tabular.Column]$FromColumn,
        [Microsoft.AnalysisServices.Tabular.Column]$ToColumn
    )

    $relationship = [Microsoft.AnalysisServices.Tabular.SingleColumnRelationship]::new()
    $relationship.Name = $Name
    $relationship.FromColumn = $FromColumn
    $relationship.ToColumn = $ToColumn
    $relationship.FromCardinality = [Microsoft.AnalysisServices.Tabular.RelationshipEndCardinality]::Many
    $relationship.ToCardinality = [Microsoft.AnalysisServices.Tabular.RelationshipEndCardinality]::One
    $relationship.CrossFilteringBehavior = [Microsoft.AnalysisServices.Tabular.CrossFilteringBehavior]::OneDirection
    $relationship.IsActive = $true
    $Model.Relationships.Add($relationship)
}

function Set-CalculatedColumn {
    param(
        [Microsoft.AnalysisServices.Tabular.Table]$Table,
        [string]$Name,
        [string]$Expression,
        [Microsoft.AnalysisServices.Tabular.DataType]$DataType,
        [string]$FormatString = ''
    )

    $column = $Table.Columns.Find($Name)
    if ($null -eq $column) {
        $column = [Microsoft.AnalysisServices.Tabular.CalculatedColumn]::new()
        $column.Name = $Name
        $Table.Columns.Add($column) | Out-Null
    }
    if ($column -isnot [Microsoft.AnalysisServices.Tabular.CalculatedColumn]) {
        throw "Column '$($Table.Name)[$Name]' exists but is not a calculated column."
    }

    $column.Expression = $Expression
    $column.DataType = $DataType
    $column.SummarizeBy = [Microsoft.AnalysisServices.Tabular.AggregateFunction]::None
    $column.FormatString = $FormatString
    return $column
}

function Set-CalculatedTableColumn {
    param(
        [Microsoft.AnalysisServices.Tabular.Table]$Table,
        [string]$Name,
        [Microsoft.AnalysisServices.Tabular.DataType]$DataType,
        [string]$FormatString = ''
    )

    $column = $Table.Columns.Find($Name)
    if ($null -eq $column) {
        $column = [Microsoft.AnalysisServices.Tabular.CalculatedTableColumn]::new()
        $column.Name = $Name
        $column.SourceColumn = "[$Name]"
        $Table.Columns.Add($column) | Out-Null
    }
    if ($column -isnot [Microsoft.AnalysisServices.Tabular.CalculatedTableColumn]) {
        throw "Column '$($Table.Name)[$Name]' exists but is not a calculated-table column."
    }

    $column.DataType = $DataType
    $column.SummarizeBy = [Microsoft.AnalysisServices.Tabular.AggregateFunction]::None
    $column.FormatString = $FormatString
    return $column
}

function Get-MeasureFormatString {
    param([string]$Name)

    $currencyMeasures = @(
        'Revenue', 'Gross Revenue', 'Net Revenue', 'Average Order Value',
        'Gross Profit', 'Customer Lifetime Value', 'Revenue by Channel',
        'AOV by Channel', 'Return Amount'
    )
    $percentageMeasures = @(
        'Gross Margin %', 'MoM Growth %', 'YoY Growth %',
        'Repeat Purchase Rate %', 'Category Revenue Share %',
        'Product Return Rate %', 'Repeat Rate by Channel %',
        'Return Rate %', 'Cancel Rate %', 'Payment Success Rate %',
        'Cohort Retention %'
    )

    if ($Name -in $currencyMeasures) { return '#,0' }
    if ($Name -in $percentageMeasures) { return '0.0%' }
    if ($Name -eq 'Average Delivery Time') { return '0.0' }
    if ($Name -eq 'Average Orders per Customer') { return '0.00' }
    return '#,0'
}

$server = [Microsoft.AnalysisServices.Tabular.Server]::new()
try {
    $server.Connect("localhost:$Port")
    if ($server.Databases.Count -ne 1) {
        throw "Expected one Power BI model on port $Port, found $($server.Databases.Count)."
    }

    $model = $server.Databases[0].Model

    $renames = [ordered]@{
        'mart mart_sales' = 'mart_sales'
        'mart mart_customers' = 'mart_customers'
        'mart mart_products' = 'mart_products'
        'mart mart_marketing' = 'mart_marketing'
    }
    foreach ($oldName in $renames.Keys) {
        $oldTable = $model.Tables.Find($oldName)
        $newTable = $model.Tables.Find($renames[$oldName])
        if ($null -ne $oldTable -and $null -eq $newTable) {
            $oldTable.Name = $renames[$oldName]
        }
    }

    $sales = Get-RequiredTable -Model $model -Name 'mart_sales'
    $customers = Get-RequiredTable -Model $model -Name 'mart_customers'
    $products = Get-RequiredTable -Model $model -Name 'mart_products'
    $marketing = Get-RequiredTable -Model $model -Name 'mart_marketing'
    $date = Get-RequiredTable -Model $model -Name 'Date'

    # Remove only visible business relationships. Hidden local-date relationships are
    # managed by Power BI and remain untouched.
    $businessRelationships = @(
        $model.Relationships | Where-Object {
            -not $_.FromTable.Name.StartsWith('LocalDateTable_') -and
            -not $_.ToTable.Name.StartsWith('LocalDateTable_')
        }
    )
    foreach ($relationship in $businessRelationships) {
        $model.Relationships.Remove($relationship) | Out-Null
    }

    Add-SingleColumnRelationship -Model $model -Name 'rel_sales_date' `
        -FromColumn $sales.Columns['order_date'] -ToColumn $date.Columns['Date']
    Add-SingleColumnRelationship -Model $model -Name 'rel_marketing_date' `
        -FromColumn $marketing.Columns['month_start'] -ToColumn $date.Columns['Date']
    Add-SingleColumnRelationship -Model $model -Name 'rel_sales_customer' `
        -FromColumn $sales.Columns['customer_id'] -ToColumn $customers.Columns['customer_id']
    Add-SingleColumnRelationship -Model $model -Name 'rel_sales_product' `
        -FromColumn $sales.Columns['product_id'] -ToColumn $products.Columns['product_id']

    Set-CalculatedColumn -Table $customers -Name 'purchase_cohort_month' `
        -Expression 'IF(ISBLANK(''mart_customers''[first_purchase_date]), BLANK(), DATE(YEAR(''mart_customers''[first_purchase_date]), MONTH(''mart_customers''[first_purchase_date]), 1))' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::DateTime) `
        -FormatString 'yyyy-MM' | Out-Null
    Set-CalculatedColumn -Table $sales -Name 'cohort_month' `
        -Expression 'RELATED(''mart_customers''[purchase_cohort_month])' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::DateTime) `
        -FormatString 'yyyy-MM' | Out-Null
    Set-CalculatedColumn -Table $sales -Name 'activity_month' `
        -Expression 'DATE(YEAR(''mart_sales''[order_date]), MONTH(''mart_sales''[order_date]), 1)' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::DateTime) `
        -FormatString 'yyyy-MM' | Out-Null
    Set-CalculatedColumn -Table $sales -Name 'cohort_age_months' `
        -Expression 'DATEDIFF(''mart_sales''[cohort_month], ''mart_sales''[activity_month], MONTH)' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::Int64) | Out-Null

    # Persist the cohort columns before defining a calculated table that depends on them.
    $model.SaveChanges() | Out-Null

    $cohortGridExpression = @'
VAR AnalysisDate =
    MAXX (
        FILTER ('mart_sales', 'mart_sales'[is_recognized_sale] = TRUE()),
        'mart_sales'[order_date]
    )
VAR LastCompleteDate =
    IF (
        AnalysisDate = EOMONTH (AnalysisDate, 0),
        AnalysisDate,
        EOMONTH (AnalysisDate, -1)
    )
VAR AnalysisMonth = DATE (YEAR (LastCompleteDate), MONTH (LastCompleteDate), 1)
VAR Cohorts =
    DISTINCT (
        SELECTCOLUMNS (
            FILTER (
                'mart_customers',
                'mart_customers'[recognized_order_count] > 0 &&
                NOT ISBLANK ('mart_customers'[purchase_cohort_month])
            ),
            "Cohort Month", 'mart_customers'[purchase_cohort_month]
        )
    )
RETURN
GENERATE (
    Cohorts,
    VAR CurrentCohort = [Cohort Month]
    VAR MaxAge = DATEDIFF (CurrentCohort, AnalysisMonth, MONTH)
    RETURN
        SELECTCOLUMNS (
            GENERATESERIES (0, MaxAge, 1),
            "Cohort Age Months", [Value]
        )
)
'@

    $cohortGrid = $model.Tables.Find('Cohort Grid')
    if ($null -eq $cohortGrid) {
        $cohortGrid = [Microsoft.AnalysisServices.Tabular.Table]::new()
        $cohortGrid.Name = 'Cohort Grid'

        $cohortPartition = [Microsoft.AnalysisServices.Tabular.Partition]::new()
        $cohortPartition.Name = 'Cohort Grid'
        $cohortPartition.Source = [Microsoft.AnalysisServices.Tabular.CalculatedPartitionSource]::new()
        $cohortGrid.Partitions.Add($cohortPartition)
        $model.Tables.Add($cohortGrid)
    }
    if ($cohortGrid.Partitions.Count -ne 1 -or
        $cohortGrid.Partitions[0].Source -isnot [Microsoft.AnalysisServices.Tabular.CalculatedPartitionSource]) {
        throw "Table 'Cohort Grid' must have exactly one calculated partition."
    }
    $cohortGrid.Partitions[0].Source.Expression = $cohortGridExpression
    Set-CalculatedTableColumn -Table $cohortGrid -Name 'Cohort Month' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::DateTime) `
        -FormatString 'yyyy-MM' | Out-Null
    Set-CalculatedTableColumn -Table $cohortGrid -Name 'Cohort Age Months' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::Int64) | Out-Null

$date.Partitions[0].Source.Expression = @'
VAR FactDates =
    UNION (
        SELECTCOLUMNS ('mart_sales', "FactDate", 'mart_sales'[order_date]),
        SELECTCOLUMNS ('mart_marketing', "FactDate", 'mart_marketing'[month_start])
    )
VAR MinFactDate = MINX (FactDates, [FactDate])
VAR MaxFactDate = MAXX (FactDates, [FactDate])
VAR LastCompleteDate =
    IF (
        MaxFactDate = EOMONTH (MaxFactDate, 0),
        MaxFactDate,
        EOMONTH (MaxFactDate, -1)
    )
RETURN
ADDCOLUMNS (
    CALENDAR (DATE(YEAR(MinFactDate), 1, 1), DATE(YEAR(MaxFactDate), 12, 31)),
    "Year", YEAR([Date]),
    "Month Number", MONTH([Date]),
    "Month Sort", YEAR([Date]) * 100 + MONTH([Date]),
    "Month", FORMAT([Date], "yyyy-MM"),
    "Quarter", "Q" & FORMAT([Date], "Q"),
    "Is Complete Month", [Date] <= LastCompleteDate
)
'@

    if ($null -eq $date.Columns.Find('Month Sort')) {
        $monthSort = [Microsoft.AnalysisServices.Tabular.CalculatedTableColumn]::new()
        $monthSort.Name = 'Month Sort'
        $monthSort.SourceColumn = '[Month Sort]'
        $monthSort.DataType = [Microsoft.AnalysisServices.Tabular.DataType]::Int64
        $monthSort.SummarizeBy = [Microsoft.AnalysisServices.Tabular.AggregateFunction]::None
        $monthSort.IsHidden = $true
        $date.Columns.Add($monthSort)
    }
    Set-CalculatedTableColumn -Table $date -Name 'Is Complete Month' `
        -DataType ([Microsoft.AnalysisServices.Tabular.DataType]::Boolean) | Out-Null
    $date.Columns['Date'].FormatString = 'dd.MM.yyyy'
    $date.Columns['Date'].IsKey = $true
    $date.Columns['Month'].SortByColumn = $date.Columns['Month Sort']
    $date.DataCategory = 'Time'

    $measuresTable = $model.Tables.Find('KPI Measures')
    if ($null -eq $measuresTable) {
        $measuresTable = [Microsoft.AnalysisServices.Tabular.Table]::new()
        $measuresTable.Name = 'KPI Measures'

        $partition = [Microsoft.AnalysisServices.Tabular.Partition]::new()
        $partition.Name = 'Measures'
        $partition.Source = [Microsoft.AnalysisServices.Tabular.CalculatedPartitionSource]::new()
        $partition.Source.Expression = 'ROW("Value", BLANK())'
        $measuresTable.Partitions.Add($partition)

        $valueColumn = [Microsoft.AnalysisServices.Tabular.CalculatedTableColumn]::new()
        $valueColumn.Name = 'Value'
        $valueColumn.SourceColumn = '[Value]'
        $valueColumn.DataType = [Microsoft.AnalysisServices.Tabular.DataType]::String
        $valueColumn.SummarizeBy = [Microsoft.AnalysisServices.Tabular.AggregateFunction]::None
        $valueColumn.IsHidden = $true
        $measuresTable.Columns.Add($valueColumn)
        $model.Tables.Add($measuresTable)
    }

    foreach ($existingMeasure in @($measuresTable.Measures)) {
        $measuresTable.Measures.Remove($existingMeasure) | Out-Null
    }

    $measureText = Get-Content -Raw -LiteralPath $MeasuresPath
    $matches = [regex]::Matches(
        $measureText,
        "(?m)^MEASURE 'Measures'\[(?<name>[^]]+)\] = (?<expression>.+)$"
    )
    if ($matches.Count -ne 34) {
        throw "Expected 34 measures in $MeasuresPath, found $($matches.Count)."
    }

    foreach ($match in $matches) {
        $measure = [Microsoft.AnalysisServices.Tabular.Measure]::new()
        $measure.Name = $match.Groups['name'].Value.Trim()
        $measure.Expression = $match.Groups['expression'].Value.Trim()
        $measure.FormatString = Get-MeasureFormatString -Name $measure.Name
        $measuresTable.Measures.Add($measure)
    }

    $model.SaveChanges() | Out-Null
    $model.RequestRefresh([Microsoft.AnalysisServices.Tabular.RefreshType]::Full)
    $model.SaveChanges() | Out-Null

    $validatedRelationships = @(
        $model.Relationships | Where-Object {
            -not $_.FromTable.Name.StartsWith('LocalDateTable_') -and
            -not $_.ToTable.Name.StartsWith('LocalDateTable_')
        }
    )
    $relationshipStates = @(
        $validatedRelationships | ForEach-Object { "$($_.Name)=$($_.State)" }
    )
    $measureErrors = @(
        $measuresTable.Measures | Where-Object {
            $_.State -ne [Microsoft.AnalysisServices.Tabular.ObjectState]::Ready
        } | ForEach-Object { "$($_.Name): $($_.State) $($_.ErrorMessage)" }
    )

    if ($validatedRelationships.Count -ne 4) {
        throw "Expected 4 business relationships, found $($validatedRelationships.Count)."
    }
    if (@($validatedRelationships | Where-Object {
        $_.State -ne [Microsoft.AnalysisServices.Tabular.ObjectState]::Ready
    }).Count -gt 0) {
        throw "Business relationships are not ready: $($relationshipStates -join '; ')"
    }
    if ($measureErrors.Count -gt 0) {
        throw "Measures contain semantic errors: $($measureErrors -join '; ')"
    }

    [pscustomobject]@{
        Database = $server.Databases[0].Name
        Tables = @($model.Tables | Where-Object { -not $_.IsHidden }).Count
        Measures = $measuresTable.Measures.Count
        BusinessRelationships = $validatedRelationships.Count
        RelationshipStates = $relationshipStates -join '; '
        MeasureErrors = $measureErrors.Count
    } | Format-List
}
finally {
    if ($server.Connected) {
        $server.Disconnect()
    }
}
