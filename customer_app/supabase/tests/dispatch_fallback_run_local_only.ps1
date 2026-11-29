param(
  [string]$ContainerName = ('myoon-fallback-local-' + (Get-Date -Format 'yyyyMMddHHmmss'))
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ordersRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$ev = Join-Path $ordersRoot 'artifacts/orders_dispatch_fallback'
New-Item -ItemType Directory -Force $ev | Out-Null

if ($ContainerName -notmatch '^myoon-fallback-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local fallback container is allowed'
}

function D([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker --context desktop-linux @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $ev $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Run-SqlFile([string]$File, [string]$LogName, [switch]$SingleTransaction, [string]$Db = 'postgres') {
  $leaf = Split-Path -Leaf $File
  D @('cp', $File, "${ContainerName}:/tmp/$leaf") 'sql_copy.log'
  $psqlArgs = @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Db, '-v', 'ON_ERROR_STOP=1')
  if ($SingleTransaction) { $psqlArgs += '-1' }
  $psqlArgs += @('-f', "/tmp/$leaf")
  D $psqlArgs $LogName
}

function Run-Scalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $res = & docker --context desktop-linux exec $ContainerName psql -h /var/run/postgresql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $res" }
  return ($res -join "`n").Trim()
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
$priorPassword = $env:POSTGRES_PASSWORD
try {
  $env:POSTGRES_PASSWORD = 'local-fallback-only'
  D @(
    'run', '-d', '--pull=never', '--name', $ContainerName,
    '--network', 'none',
    '--tmpfs', '/var/lib/postgresql/data:rw,nosuid,nodev,size=1024m',
    '-e', 'POSTGRES_PASSWORD',
    'public.ecr.aws/supabase/postgres:17.11.0.006',
    'postgres', '-D', '/etc/postgresql',
    '-c', 'listen_addresses=',
    '-c', 'unix_socket_directories=/var/run/postgresql'
  ) 'sql_container.log'
} finally {
  $env:POSTGRES_PASSWORD = $priorPassword
}

try {
  $containerInfo = (& docker --context desktop-linux inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -in @('bind', 'volume') }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }

  $ready = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    & docker --context desktop-linux exec $ContainerName pg_isready -h /var/run/postgresql -U postgres *> $null
    if ($LASTEXITCODE -eq 0) {
      $logs = & docker --context desktop-linux logs $ContainerName 2>&1
      if (($logs -join '') -match 'PostgreSQL init process complete') {
        $ready = $true
        $ErrorActionPreference = $prevEap
        break
      }
    }
    $ErrorActionPreference = $prevEap
    Start-Sleep -Milliseconds 500
  }
  if (-not $ready) { throw 'Disposable local PostgreSQL did not become ready' }

  Run-Scalar 'select version()' | Out-File (Join-Path $ev 'sql_version.log')
  Write-Host "PostgreSQL 17 initialized successfully."

  # 1. Apply baseline migrations
  Write-Host "Applying baseline migrations 001-009..."
  $migrations = @(
    '20261029172036_create_profiles.sql',
    '20261104060738_home_catalog.sql',
    '20261105085901_store_hours_exception_fix.sql',
    '20261105183422_search_catalog.sql',
    '20261106053715_search_stores.sql',
    '20261106175528_product_details.sql',
    '20261107071409_cart.sql',
    '20261107135333_customer_addresses.sql',
    '20261109122703_checkout_quotes.sql'
  )
  foreach ($m in $migrations) {
    Run-SqlFile (Join-Path $ordersRoot "supabase/migrations/$m") "sql_m_$m.log" -SingleTransaction
  }

  # 2. Apply Proposals 011 to 017
  Write-Host "Applying Proposals 011 through 017..."
  $proposals = @(
    '011_orders_foundation.sql',
    '011_atomic_order_creation.sql',
    '012_order_history_and_details.sql',
    '013_order_cancellation.sql',
    '014_seller_fulfillment.sql',
    '015_dispatch_foundation.sql',
    '016_rider_acceptance.sql',
    '017_dispatch_fallback_and_notifications.sql'
  )
  foreach ($p in $proposals) {
    Run-SqlFile (Join-Path $ordersRoot "supabase/proposals/$p") "sql_p_$p.log" -SingleTransaction
  }

  # 3. Copy test sql files to container /tmp
  Write-Host "Staging test fixtures and test files into container..."
  foreach ($tf in (Get-ChildItem (Join-Path $ordersRoot 'supabase/tests/*.sql'))) {
    D @('cp', $tf.FullName, "${ContainerName}:/tmp/$($tf.Name)") 'sql_copy_tests.log'
  }

  # 4. Run Step 7C Unit Tests
  Write-Host "Running Step 7C Unit Tests (dispatch_fallback_local_only.sql)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/dispatch_fallback_local_only.sql') 'sql_tests_step7c.log'
  Write-Host "PASS: Step 7C Unit Tests completed successfully."

  # 5. Run Step 7C Rollback & Recovery Test
  Write-Host "Running Step 7C Rollback & Recovery Test..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/dispatch_fallback_rollback_local_only.sql') 'sql_rollback_step7c.log'
  Write-Host "PASS: Step 7C Rollback & Recovery Test completed successfully."

  # 6. Re-run Step 7C Unit Tests after Recovery
  Write-Host "Re-running Step 7C Unit Tests post-recovery..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/dispatch_fallback_local_only.sql') 'sql_tests_post_recovery.log'
  Write-Host "PASS: Post-recovery verification passed."

  # 6. Run Regression Suites in a dedicated clean database
  Write-Host "Setting up clean regression database (reg_fallback_clean)..."
  $regDb = 'reg_fallback_clean'
  D @('exec', $ContainerName, 'createdb', '-h', '/var/run/postgresql', '-U', 'postgres', $regDb) 'reg_createdb.log'
  D @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $regDb, '-v', 'ON_ERROR_STOP=1', '-c', 'create schema extensions; create extension pgcrypto with schema extensions; create extension \"uuid-ossp\" with schema extensions;') 'reg_ext.log'
  D @('exec', $ContainerName, 'pg_dump', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', 'postgres', '--schema-only', '--schema=auth', '--no-owner', '--no-privileges', '-f', '/tmp/reg-auth.sql') 'reg_dump.log'
  D @('exec', $ContainerName, 'sh', '-c', "sed '/^CREATE TRIGGER .*public.create_customer_profile()/d' /tmp/reg-auth.sql > /tmp/reg-auth-clean.sql") 'reg_sed.log'
  D @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $regDb, '-v', 'ON_ERROR_STOP=1', '-f', '/tmp/reg-auth-clean.sql') 'reg_auth.log'
  D @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $regDb, '-c', 'grant usage on schema auth to anon,authenticated;') 'reg_grant.log'

  # Apply baseline migrations and proposals to regDb
  foreach ($m in $migrations) {
    Run-SqlFile (Join-Path $ordersRoot "supabase/migrations/$m") "reg_m_$m.log" -SingleTransaction -Db $regDb
  }
  foreach ($p in $proposals) {
    Run-SqlFile (Join-Path $ordersRoot "supabase/proposals/$p") "reg_p_$p.log" -SingleTransaction -Db $regDb
  }

  Write-Host "Running Orders Foundation Regression (Proposal 011)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/orders_foundation_local_only.sql') 'regression_011.log' -Db $regDb

  Write-Host "Running Order History Regression (Proposal 012)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/order_history_local_only.sql') 'regression_012.log' -Db $regDb

  Write-Host "Running Order Cancellation Regression (Proposal 013)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/order_cancellation_local_only.sql') 'regression_013.log' -Db $regDb

  Write-Host "Running Seller Fulfillment Regression (Proposal 014)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/seller_fulfillment_local_only.sql') 'regression_014.log' -Db $regDb

  Write-Host "Running Dispatch Foundation Regression (Proposal 015)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/dispatch_foundation_local_only.sql') 'regression_015.log' -Db $regDb

  Write-Host "Running Cart Regression..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/cart_local_only.sql') 'regression_cart.log' -Db $regDb

  Write-Host "Running Address Regression..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/customer_addresses_local_only.sql') 'regression_address.log' -Db $regDb

  Write-Host "Running Checkout Quotes Regression..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/checkout_quotes_local_only.sql') 'regression_quotes.log' -Db $regDb

  Write-Host "Running Rider Acceptance Regression (Proposal 016)..."
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/rider_acceptance_fixtures_local_only.sql') 'regression_016_fixtures.log' -Db $regDb
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/rider_acceptance_local_only.sql') 'regression_016.log' -Db $regDb
  Run-SqlFile (Join-Path $ordersRoot 'supabase/tests/rider_acceptance_edge_local_only.sql') 'regression_016_edge.log' -Db $regDb

  # 7. Run Step 7C Concurrency Races
  Write-Host "Running Step 7C Concurrency Races..."
  & (Join-Path $PSScriptRoot 'dispatch_fallback_concurrency_local_only.ps1') -ContainerName $ContainerName -Database 'postgres'

  Write-Host "ALL LOCAL STEP 7C VERIFICATION CHECKS PASSED SUCCESSFULLY!"

} finally {
  Write-Host "Cleaning up disposable container $ContainerName..."
  & docker --context desktop-linux rm -f $ContainerName *> $null
}
