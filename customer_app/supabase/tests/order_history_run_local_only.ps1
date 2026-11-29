param([string]$ContainerName = ('myoon-history-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ordersRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$historyEvidence = Join-Path $ordersRoot 'artifacts/orders_history'
New-Item -ItemType Directory -Force $historyEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-history-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local history container is allowed'
}

function Invoke-HistoryDocker([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $historyEvidence $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Invoke-HistorySqlFile([string]$File, [string]$LogName) {
  $ordersLeaf = Split-Path -Leaf $File
  Invoke-HistoryDocker @('cp', $File, "${ContainerName}:/tmp/$ordersLeaf") 'sql_copy.log'
  $ordersPsqlArgs = @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($ordersLeaf -like '*_customer_addresses.sql' -or $ordersLeaf -like '*_cart.sql' -or $ordersLeaf -eq '010_checkout_quotes.sql' -or $ordersLeaf -eq '011_orders_foundation.sql' -or $ordersLeaf -eq '011_atomic_order_creation.sql' -or $ordersLeaf -eq '012_order_history_and_details.sql') {
    $ordersPsqlArgs += '-1'
  }
  $ordersPsqlArgs += @('-f', "/tmp/$ordersLeaf")
  Invoke-HistoryDocker $ordersPsqlArgs $LogName
}

function Invoke-HistoryScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $ordersResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $ordersResult" }
  return ($ordersResult -join "`n").Trim()
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
Invoke-HistoryDocker @('run', '-d', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-history-only', 'public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $historyReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $historyReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $historyReady) { throw 'Disposable local PostgreSQL did not become ready' }

  Invoke-HistoryScalar 'select version()' | Out-File (Join-Path $historyEvidence 'sql_version.log')

  # 1. Apply baseline migrations 001-006, 008, 009
  Write-Host "Applying baseline migrations 001-009..."
  $versionedMigrations = @(Get-ChildItem (Join-Path $ordersRoot 'supabase/migrations/*.sql') | Where-Object { $_.Name -notlike '*checkout_quotes.sql' } | Sort-Object Name)
  foreach ($migration in $versionedMigrations) {
    Invoke-HistorySqlFile $migration.FullName "sql_base_$($migration.BaseName).log"
  }

  # 2. Apply Checkout Quotes (Proposal 010)
  Write-Host "Applying Checkout Quotes (Proposal 010)..."
  Invoke-HistorySqlFile (Join-Path $ordersRoot 'supabase/migrations/20261109122703_checkout_quotes.sql') 'sql_010_checkout_quotes.log'

  # 3. Apply Orders Foundation (Proposal 011)
  Write-Host "Applying Orders Foundation (Proposal 011)..."
  Invoke-HistorySqlFile (Join-Path $ordersRoot 'supabase/proposals/011_orders_foundation.sql') 'sql_011_orders_foundation.log'

  # 4. Apply Atomic Order Creation (Step 3)
  Write-Host "Applying Atomic Order Creation (Proposal 011b)..."
  Invoke-HistorySqlFile (Join-Path $ordersRoot 'supabase/proposals/011_atomic_order_creation.sql') 'sql_011_atomic_creation.log'

  # 5. Apply Order History & Details (Proposal 012)
  Write-Host "Applying Order History & Details (Proposal 012)..."
  Invoke-HistorySqlFile (Join-Path $ordersRoot 'supabase/proposals/012_order_history_and_details.sql') 'sql_012_order_history.log'

  # 6. Run Order History Test Suite
  Write-Host "Running Order History & Details local test suite..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'order_history_local_only.sql') 'sql_tests.log'

  # 7. Run Rollback & Recovery Test
  Write-Host "Running Proposal 012 rollback & recovery test..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'order_history_rollback_local_only.sql') 'sql_rollback.log'

  # 8. Post-Rollback Re-run of Tests to Confirm Stability
  Write-Host "Re-running Order History test suite after recovery..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'order_history_local_only.sql') 'sql_post_recovery_tests.log'

  # 9. Run Regression Suites
  Write-Host "Running Orders Foundation regression suite..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'orders_foundation_local_only.sql') 'sql_regression_orders_foundation.log'

  Write-Host "Running Cart regression suite..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'cart_local_only.sql') 'sql_regression_cart.log'

  Write-Host "Running Address regression suite..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'customer_addresses_local_only.sql') 'sql_regression_address.log'

  Write-Host "Running Checkout Quotes regression suite..."
  Invoke-HistorySqlFile (Join-Path $PSScriptRoot 'checkout_quotes_local_only.sql') 'sql_regression_quotes.log'

  Write-Host "All local PostgreSQL 17 checks passed successfully!"
} finally {
  Write-Host "Cleaning up disposable container $ContainerName..."
  & docker rm -f $ContainerName *> $null
}
