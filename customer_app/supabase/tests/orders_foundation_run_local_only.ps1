param([string]$ContainerName = ('myoon-orders-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ordersRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$ordersEvidence = Join-Path $ordersRoot 'artifacts/orders_foundation'
New-Item -ItemType Directory -Force $ordersEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-orders-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local orders container is allowed'
}

function Invoke-OrdersDocker([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $ordersEvidence $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Invoke-OrdersSqlFile([string]$File, [string]$LogName) {
  $ordersLeaf = Split-Path -Leaf $File
  Invoke-OrdersDocker @('cp', $File, "${ContainerName}:/tmp/$ordersLeaf") 'sql_copy.log'
  $ordersPsqlArgs = @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($ordersLeaf -like '*_customer_addresses.sql' -or $ordersLeaf -like '*_cart.sql' -or $ordersLeaf -eq '010_checkout_quotes.sql' -or $ordersLeaf -eq '011_orders_foundation.sql') {
    $ordersPsqlArgs += '-1'
  }
  $ordersPsqlArgs += @('-f', "/tmp/$ordersLeaf")
  Invoke-OrdersDocker $ordersPsqlArgs $LogName
}

function Invoke-OrdersScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $ordersResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $ordersResult" }
  return ($ordersResult -join "`n").Trim()
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
Invoke-OrdersDocker @('run', '-d', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-orders-only', 'public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $ordersReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $ordersReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ordersReady) { throw 'Disposable local PostgreSQL did not become ready' }

  Invoke-OrdersScalar 'select version()' | Out-File (Join-Path $ordersEvidence 'sql_version.log')

  # 1. Apply baseline migrations 001-006, 008, 009
  Write-Host "Applying baseline migrations 001-009..."
  $versionedMigrations = @(Get-ChildItem (Join-Path $ordersRoot 'supabase/migrations/*.sql') | Where-Object { $_.Name -notlike '*checkout_quotes.sql' } | Sort-Object Name)
  foreach ($migration in $versionedMigrations) {
    Invoke-OrdersSqlFile $migration.FullName "sql_base_$($migration.BaseName).log"
  }

  # 2. Apply Checkout Quotes (Proposal 010)
  Write-Host "Applying Checkout Quotes (Proposal 010)..."
  Invoke-OrdersSqlFile (Join-Path $ordersRoot 'supabase/migrations/20261109122703_checkout_quotes.sql') 'sql_010_checkout_quotes.log'

  # 3. Apply Orders Foundation (Proposal 011)
  Write-Host "Applying Orders Foundation (Proposal 011)..."
  Invoke-OrdersSqlFile (Join-Path $ordersRoot 'supabase/proposals/011_orders_foundation.sql') 'sql_011_orders_foundation.log'

  # 4. Run Orders Foundation Test Suite
  Write-Host "Running Orders Foundation SQL security & constraint suite..."
  Invoke-OrdersSqlFile (Join-Path $PSScriptRoot 'orders_foundation_local_only.sql') 'sql_tests.log'

  # 5. Run Regression Suites
  Write-Host "Running Cart & Address regression suites..."
  Invoke-OrdersSqlFile (Join-Path $PSScriptRoot 'cart_local_only.sql') 'sql_cart_regression.log'
  Invoke-OrdersSqlFile (Join-Path $PSScriptRoot 'customer_addresses_local_only.sql') 'sql_address_regression.log'

  # 6. Run Rollback & Recovery Test
  Write-Host "Running Proposal 011 rollback & recovery test..."
  Invoke-OrdersSqlFile (Join-Path $PSScriptRoot 'orders_foundation_rollback_local_only.sql') 'sql_rollback.log'

  # 7. Post-Rollback Re-run of Tests to Confirm Stability
  Write-Host "Re-running Orders Foundation test suite after rollback/recovery..."
  Invoke-OrdersSqlFile (Join-Path $PSScriptRoot 'orders_foundation_local_only.sql') 'sql_post_recovery_tests.log'

  Write-Host "All local PostgreSQL 17 checks passed successfully!"
} finally {
  Write-Host "Cleaning up disposable container $ContainerName..."
  & docker rm -f $ContainerName *> $null
}
