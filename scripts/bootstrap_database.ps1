[CmdletBinding()]
param(
    [string]$ServerHost = "localhost",
    [ValidateRange(1, 65535)]
    [int]$Port = 5432,
    [string]$AdminDatabase = "postgres",
    [string]$AdminUser = "postgres",
    [string]$Database = "ecommerce_analytics",
    [string]$AppUser = "analytics",
    [switch]$SkipDataGeneration,
    [switch]$ResetData,
    [switch]$ResetRolePassword
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$psql = Get-Command psql -ErrorAction Stop

function ConvertTo-PlainText {
    param([Parameter(Mandatory)][securestring]$SecureValue)

    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecureValue)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    }
    finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
}

function Get-DatabasePassword {
    param(
        [Parameter(Mandatory)][string]$EnvironmentVariable,
        [Parameter(Mandatory)][string]$Prompt
    )

    $existingValue = [Environment]::GetEnvironmentVariable($EnvironmentVariable)
    if (-not [string]::IsNullOrWhiteSpace($existingValue)) {
        return $existingValue
    }

    $secureValue = Read-Host -AsSecureString -Prompt $Prompt
    return ConvertTo-PlainText -SecureValue $secureValue
}

function Invoke-PsqlFile {
    param(
        [Parameter(Mandatory)][string]$User,
        [Parameter(Mandatory)][string]$Password,
        [Parameter(Mandatory)][string]$TargetDatabase,
        [Parameter(Mandatory)][string]$Path
    )

    $previousPassword = $env:PGPASSWORD
    try {
        $env:PGPASSWORD = $Password
        & $psql.Source -X -v ON_ERROR_STOP=1 `
            -h $ServerHost -p $Port -U $User -d $TargetDatabase -f $Path
        if ($LASTEXITCODE -ne 0) {
            throw "psql failed for $Path with exit code $LASTEXITCODE"
        }
    }
    finally {
        if ($null -eq $previousPassword) {
            Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
        }
        else {
            $env:PGPASSWORD = $previousPassword
        }
    }
}

function Invoke-AdminSql {
    param(
        [Parameter(Mandatory)][string]$AdminPassword,
        [Parameter(Mandatory)][string]$ApplicationPassword,
        [Parameter(Mandatory)][string]$Sql
    )

    $managedVariables = @(
        'POSTGRES_APP_USER',
        'POSTGRES_APP_PASSWORD',
        'POSTGRES_APP_DATABASE'
    )
    $previousValues = @{}
    foreach ($name in $managedVariables) {
        $previousValues[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    $previousPgPassword = $env:PGPASSWORD

    try {
        $env:PGPASSWORD = $AdminPassword
        $env:POSTGRES_APP_USER = $AppUser
        $env:POSTGRES_APP_PASSWORD = $ApplicationPassword
        $env:POSTGRES_APP_DATABASE = $Database

        $result = $Sql | & $psql.Source -X -q -A -t -v ON_ERROR_STOP=1 `
            -h $ServerHost -p $Port -U $AdminUser -d $AdminDatabase
        if ($LASTEXITCODE -ne 0) {
            throw "PostgreSQL administrator command failed (exit code $LASTEXITCODE)"
        }
        return $result
    }
    finally {
        if ($null -eq $previousPgPassword) {
            Remove-Item Env:PGPASSWORD -ErrorAction SilentlyContinue
        }
        else {
            $env:PGPASSWORD = $previousPgPassword
        }

        foreach ($name in $managedVariables) {
            $previousValue = $previousValues[$name]
            if ($null -eq $previousValue) {
                Remove-Item "Env:$name" -ErrorAction SilentlyContinue
            }
            else {
                [Environment]::SetEnvironmentVariable($name, $previousValue)
            }
        }
    }
}

function Get-AdminObjectState {
    param(
        [Parameter(Mandatory)][string]$AdminPassword,
        [Parameter(Mandatory)][string]$ApplicationPassword
    )

    $stateSql = @'
\getenv app_user POSTGRES_APP_USER
\getenv app_database POSTGRES_APP_DATABASE
SELECT
    CASE WHEN EXISTS (
        SELECT 1 FROM pg_roles WHERE rolname = :'app_user'
    ) THEN '1' ELSE '0' END
    || ',' ||
    CASE WHEN EXISTS (
        SELECT 1 FROM pg_database WHERE datname = :'app_database'
    ) THEN '1' ELSE '0' END
    || ',' ||
    CASE WHEN EXISTS (
        SELECT 1
        FROM pg_roles
        WHERE rolname = :'app_user'
          AND (rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls)
    ) THEN '1' ELSE '0' END;
'@

    $stateOutput = Invoke-AdminSql `
        -AdminPassword $AdminPassword `
        -ApplicationPassword $ApplicationPassword `
        -Sql $stateSql
    $stateLine = (@($stateOutput) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 1).Trim()
    if ($stateLine -notmatch '^(?<role>[01]),(?<database>[01]),(?<privileged>[01])$') {
        throw "Unexpected PostgreSQL preflight result: '$stateLine'"
    }

    return [pscustomobject]@{
        RoleExists = $Matches.role -eq '1'
        DatabaseExists = $Matches.database -eq '1'
        RolePrivileged = $Matches.privileged -eq '1'
    }
}

function Invoke-AdminBootstrap {
    param(
        [Parameter(Mandatory)][string]$AdminPassword,
        [Parameter(Mandatory)][string]$ApplicationPassword
    )

    $bootstrapSql = @'
\getenv app_user POSTGRES_APP_USER
\getenv app_password POSTGRES_APP_PASSWORD
\getenv app_database POSTGRES_APP_DATABASE

SELECT format('CREATE ROLE %I LOGIN PASSWORD %L', :'app_user', :'app_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'app_user')
\gexec

SELECT format('CREATE DATABASE %I OWNER %I', :'app_database', :'app_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'app_database')
\gexec
'@

    Invoke-AdminSql `
        -AdminPassword $AdminPassword `
        -ApplicationPassword $ApplicationPassword `
        -Sql $bootstrapSql | Out-Null

    if ($ResetRolePassword) {
        $resetRoleSql = @'
\getenv app_user POSTGRES_APP_USER
\getenv app_password POSTGRES_APP_PASSWORD
SELECT format('ALTER ROLE %I WITH LOGIN PASSWORD %L', :'app_user', :'app_password')
\gexec
'@
        Invoke-AdminSql `
            -AdminPassword $AdminPassword `
            -ApplicationPassword $ApplicationPassword `
            -Sql $resetRoleSql | Out-Null
    }
}

$adminPassword = $null
$appPassword = $null

Push-Location $repoRoot
try {
    if ($AppUser -eq $AdminUser) {
        throw "AppUser must be different from AdminUser"
    }
    if ($AppUser -match '^pg_' -or $AppUser -eq 'postgres') {
        throw "AppUser cannot target a PostgreSQL system or reserved role"
    }
    if (@('postgres', 'template0', 'template1') -contains $Database) {
        throw "Database cannot target a PostgreSQL system database"
    }

    $adminPassword = Get-DatabasePassword `
        -EnvironmentVariable 'POSTGRES_ADMIN_PASSWORD' `
        -Prompt "Password for PostgreSQL administrator '$AdminUser'"
    $appPassword = Get-DatabasePassword `
        -EnvironmentVariable 'POSTGRES_PASSWORD' `
        -Prompt "Password to set for application role '$AppUser'"

    if ($appPassword -eq 'change_me') {
        throw "POSTGRES_PASSWORD must not use the placeholder value 'change_me'"
    }

    $objectState = Get-AdminObjectState `
        -AdminPassword $adminPassword `
        -ApplicationPassword $appPassword
    if ($objectState.RolePrivileged) {
        throw "Existing role '$AppUser' is privileged and cannot be used as the application role"
    }
    $databaseExists = $objectState.DatabaseExists
    if ($databaseExists -and -not $ResetData) {
        throw "Database '$Database' already exists. Re-run with -ResetData only if its demo data may be replaced."
    }

    Write-Host "[1/6] Creating role '$AppUser' and database '$Database'..."
    Invoke-AdminBootstrap `
        -AdminPassword $adminPassword `
        -ApplicationPassword $appPassword

    if (-not $SkipDataGeneration) {
        $python = Get-Command python -ErrorAction Stop
        Write-Host "[2/6] Generating deterministic demo data..."
        & $python.Source -m scripts.generate_demo_data
        if ($LASTEXITCODE -ne 0) {
            throw "Demo data generation failed with exit code $LASTEXITCODE"
        }
    }
    else {
        Write-Host "[2/6] Reusing existing files in data/processed..."
    }

    Write-Host "[3/6] Applying schema and indexes..."
    Invoke-PsqlFile -User $AppUser -Password $appPassword -TargetDatabase $Database `
        -Path (Join-Path $repoRoot 'sql/01_schema/001_create_tables.sql')
    Invoke-PsqlFile -User $AppUser -Password $appPassword -TargetDatabase $Database `
        -Path (Join-Path $repoRoot 'sql/01_schema/002_create_indexes.sql')

    Write-Host "[4/6] Loading demo data..."
    Invoke-PsqlFile -User $AppUser -Password $appPassword -TargetDatabase $Database `
        -Path (Join-Path $repoRoot 'sql/02_seed/001_load_demo_data.sql')

    Write-Host "[5/6] Creating analytical marts..."
    $martFiles = Get-ChildItem (Join-Path $repoRoot 'sql/03_marts') -Filter '*.sql' |
        Sort-Object Name
    foreach ($martFile in $martFiles) {
        Invoke-PsqlFile -User $AppUser -Password $appPassword -TargetDatabase $Database `
            -Path $martFile.FullName
    }

    Write-Host "[6/6] Running PostgreSQL integration tests..."
    $testFiles = Get-ChildItem (Join-Path $repoRoot 'tests/sql') -Filter '*.sql' |
        Sort-Object Name
    foreach ($testFile in $testFiles) {
        Invoke-PsqlFile -User $AppUser -Password $appPassword -TargetDatabase $Database `
            -Path $testFile.FullName
    }

    Write-Host "Database bootstrap completed successfully."
    Write-Host "Power BI target: $ServerHost`:$Port/$Database (user: $AppUser)"
}
finally {
    $adminPassword = $null
    $appPassword = $null
    Pop-Location
}
