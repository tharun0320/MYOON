param(
  [switch]$Initialize,
  [switch]$Regression,
  [switch]$FocusedOnly,
  [string]$Database = 'postgres'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$ev = Join-Path $root 'artifacts/online_payments'
New-Item -ItemType Directory -Force $ev | Out-Null

if (@(Get-ChildItem Env: | Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count) {
  throw 'Docker overrides prohibited'
}
if ((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine') {
  throw 'Not local Docker'
}

function D([string[]]$a) {
  $o = & docker --context desktop-linux @a 2>&1
  if ($LASTEXITCODE) { throw ($o -join "`n") }
  return $o
}

if ($Initialize) {
  $c = 'myoon-payments-' + (Get-Date -Format yyyyMMddHHmmss)
  if (@(D @('ps', '-a', '--format', '{{.Names}}')) -contains $c) { throw 'Name occupied' }
  D @('ps', '-a', '--format', '{{.ID}} {{.Names}} {{.Status}}') | Set-Content "$ev/containers_before.txt"
  
  $priorPassword = $env:POSTGRES_PASSWORD
  try {
    $env:POSTGRES_PASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    D @(
      'run', '-d', '--pull=never', '--name', $c, '--network', 'none',
      '--tmpfs', '/var/lib/postgresql/data:rw,nosuid,nodev,size=2048m',
      '-e', 'POSTGRES_PASSWORD',
      'public.ecr.aws/supabase/postgres:17.11.0.006',
      'postgres', '-D', '/etc/postgresql',
      '-c', 'listen_addresses=',
      '-c', 'unix_socket_directories=/var/run/postgresql'
    ) | Set-Content "$ev/container_id.txt"
  } finally {
    $env:POSTGRES_PASSWORD = $priorPassword
  }
  $c | Set-Content "$ev/container.txt"

  $ready = $false
  for ($n = 0; $n -lt 60; $n++) {
    & docker --context desktop-linux exec $c pg_isready -h /var/run/postgresql -U postgres *> $null
    if (!$LASTEXITCODE -and ((D @('logs', $c)) -join '') -match 'PostgreSQL init process complete') {
      $ready = $true
      break
    }
    Start-Sleep -Milliseconds 500
  }
  if (!$ready) { throw 'Startup timeout' }
} else {
  if (!(Test-Path "$ev/container.txt")) {
    throw "container.txt not found. Run with -Initialize first."
  }
  $c = (Get-Content "$ev/container.txt").Trim()
}

$i = (D @('inspect', $c) | ConvertFrom-Json)[0]
if ($i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts | Where-Object Type -in @('bind', 'volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count) {
  throw 'Isolation verification failed'
}

function Run([string]$path, [string]$log) {
  D @('cp', $path, "${c}:/tmp/test.sql") | Out-Null
  $sqlArgs = @('exec', $c, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-v', 'ON_ERROR_STOP=1')
  if ($path -match '[/\\](proposals|migrations)[/\\]') { $sqlArgs += '-1' }
  $sqlArgs += @('-f', '/tmp/test.sql')
  try {
    $out = D $sqlArgs
    $out | Set-Content "$ev/$log"
    Write-Host "PASS $log"
    return $out
  } catch {
    $_ | Out-File "$ev/$log"
    throw "SQL failed: $log"
  }
}

if ($Initialize) {
  D @('exec', $c, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-Atc', 'select version()') | Set-Content "$ev/version.txt"
  
  Write-Host "Applying baseline migrations..."
  $migrations = @(
    '20261029172036_create_profiles',
    '20261104060738_home_catalog',
    '20261105085901_store_hours_exception_fix',
    '20261105183422_search_catalog',
    '20261106053715_search_stores',
    '20261106175528_product_details',
    '20261107071409_cart',
    '20261107135333_customer_addresses',
    '20261109122703_checkout_quotes'
  )
  foreach ($m in $migrations) {
    Run "$root/supabase/migrations/$m.sql" "$m.log" | Out-Null
  }

  Write-Host "Applying proposals 011-020..."
  $proposals = @(
    '011_orders_foundation',
    '011_atomic_order_creation',
    '012_order_history_and_details',
    '013_order_cancellation',
    '014_seller_fulfillment',
    '015_dispatch_foundation',
    '016_rider_acceptance',
    '017_dispatch_fallback_and_notifications',
    '018_verified_boutique_handover',
    '019_verified_delivery_cod',
    '020_orders_security_reliability'
  )
  foreach ($p in $proposals) {
    Run "$root/supabase/proposals/$p.sql" "$p.log" | Out-Null
  }

  Write-Host "Applying Proposal 021 (Online Payments Foundation)..."
  Run "$root/supabase/proposals/021_online_payments_foundation.sql" "021_online_payments_foundation.log" | Out-Null

  Write-Host "Applying Gate C fixtures..."
  Run "$root/supabase/tests/orders_atomic_fixtures_local_only.sql" "fixtures.log" | Out-Null
}

Write-Host "Ensuring test cart and stock..."
$reseedSql = @"
truncate public.orders cascade;
truncate public.checkout_quotes cascade;
truncate public.payment_attempts cascade;
delete from public.cart_lines;
delete from public.customer_carts;
update public.product_offers set stock_quantity = 10, in_stock = true where id = 'gate-c-010-offer';

insert into public.customer_addresses (
  id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
) values (
  'c0100000-0000-4000-8000-000000000008', '00000000-0000-0000-0000-00000000ad77',
  'User A', '9999999999', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
) on conflict (id) do nothing;

insert into public.customer_carts (id, user_id, store_id)
values ('c0100000-0000-4000-8000-000000000009', '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-store')
on conflict (id) do nothing;

insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
values ('c0100000-0000-4000-8000-000000000010', 'c0100000-0000-4000-8000-000000000009',
        '00000000-0000-0000-0000-00000000ad77', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
on conflict (id) do nothing;
"@
D @('exec', $c, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-v', 'ON_ERROR_STOP=1', '-c', $reseedSql) | Out-Null

Write-Host "Re-applying Proposal 021 (Online Payments Foundation)..."
Run "$root/supabase/proposals/021_online_payments_foundation.sql" "021_online_payments_foundation.log" | Out-Null

Write-Host "Applying Proposal 022 (Cashfree Hardening)..."
Run "$root/supabase/proposals/022_online_payments_cashfree_hardening.sql" "022_online_payments_cashfree_hardening.log" | Out-Null

Write-Host "Executing Online Payments Test Suite..."
$testOut = Run "$root/supabase/tests/online_payments_local_only.sql" "online_payments_test.log"
$testOut | ForEach-Object {
  if ($_ -match '^(PASS:|===|NOTICE:)') { Write-Host $_ }
}

Write-Host "Executing Proposal 022 Hardening Test Suite..."
$hTestOut = Run "$root/supabase/tests/online_payments_hardening_local_only.sql" "online_payments_hardening_test.log"
$hTestOut | ForEach-Object {
  if ($_ -match '^(PASS:|===|NOTICE:)') { Write-Host $_ }
}

Write-Host "Executing Phase P4B1 Security & Concurrency Test Suite..."
$p4b1Out = Run "$root/supabase/tests/online_payments_p4b1_security_concurrency_local_only.sql" "online_payments_p4b1_security_test.log"
$p4b1Out | ForEach-Object {
  if ($_ -match '^(PASS:|===|NOTICE:)') { Write-Host $_ }
}

if ($Regression) {
  Write-Host "Resetting fixtures for Core Regressions..."
  D @('exec', $c, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-v', 'ON_ERROR_STOP=1', '-c', $reseedSql) | Out-Null
  Write-Host "Running Core Regressions..."
  $regressions = @('orders_atomic', 'order_cancellation', 'order_history', 'orders_foundation', 'checkout_quotes')
  foreach ($r in $regressions) {
    # Reset fixtures before each regression if needed
    D @('exec', $c, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-v', 'ON_ERROR_STOP=1', '-c', $reseedSql) | Out-Null
    Run "$root/supabase/tests/${r}_local_only.sql" "regression_$r.log" | Out-Null
  }
}

Write-Host "SUCCESS: Phase P2 Online Payments tests passed. Container $c retained with --network none."
