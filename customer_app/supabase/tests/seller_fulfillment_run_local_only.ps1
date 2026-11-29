param([string]$ContainerName = ('myoon-fulfill-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ordersRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$fulfillEvidence = Join-Path $ordersRoot 'artifacts/orders_fulfillment'
New-Item -ItemType Directory -Force $fulfillEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-fulfill-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local fulfillment container is allowed'
}

function Invoke-FulfillDocker([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $fulfillEvidence $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Invoke-FulfillSqlFile([string]$File, [string]$LogName) {
  $ordersLeaf = Split-Path -Leaf $File
  Invoke-FulfillDocker @('cp', $File, "${ContainerName}:/tmp/$ordersLeaf") 'sql_copy.log'
  $ordersPsqlArgs = @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($ordersLeaf -like '*_customer_addresses.sql' -or $ordersLeaf -like '*_cart.sql' -or $ordersLeaf -eq '010_checkout_quotes.sql' -or $ordersLeaf -eq '011_orders_foundation.sql' -or $ordersLeaf -eq '011_atomic_order_creation.sql' -or $ordersLeaf -eq '012_order_history_and_details.sql' -or $ordersLeaf -eq '013_order_cancellation.sql' -or $ordersLeaf -eq '014_seller_fulfillment.sql') {
    $ordersPsqlArgs += '-1'
  }
  $ordersPsqlArgs += @('-f', "/tmp/$ordersLeaf")
  Invoke-FulfillDocker $ordersPsqlArgs $LogName
}

function Invoke-FulfillScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $ordersResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $ordersResult" }
  return ($ordersResult -join "`n").Trim()
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
Invoke-FulfillDocker @('run', '-d', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-fulfill-only', 'public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $fulfillReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $fulfillReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $fulfillReady) { throw 'Disposable local PostgreSQL did not become ready' }

  Invoke-FulfillScalar 'select version()' | Out-File (Join-Path $fulfillEvidence 'sql_version.log')

  # 1. Apply baseline migrations 001-006, 008, 009
  Write-Host "Applying baseline migrations 001-009..."
  $versionedMigrations = @(Get-ChildItem (Join-Path $ordersRoot 'supabase/migrations/*.sql') | Where-Object { $_.Name -notlike '*checkout_quotes.sql' } | Sort-Object Name)
  foreach ($migration in $versionedMigrations) {
    Invoke-FulfillSqlFile $migration.FullName "sql_base_$($migration.BaseName).log"
  }

  # 2. Apply Checkout Quotes (Proposal 010)
  Write-Host "Applying Checkout Quotes (Proposal 010)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/migrations/20261109122703_checkout_quotes.sql') 'sql_010_checkout_quotes.log'

  # 3. Apply Orders Foundation (Proposal 011)
  Write-Host "Applying Orders Foundation (Proposal 011)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/proposals/011_orders_foundation.sql') 'sql_011_orders_foundation.log'

  # 4. Apply Atomic Order Creation (Step 3)
  Write-Host "Applying Atomic Order Creation (Proposal 011b)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/proposals/011_atomic_order_creation.sql') 'sql_011_atomic_creation.log'

  # 5. Apply Order History & Details (Proposal 012)
  Write-Host "Applying Order History & Details (Proposal 012)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/proposals/012_order_history_and_details.sql') 'sql_012_order_history.log'

  # 6. Apply Order Cancellation (Proposal 013)
  Write-Host "Applying Order Cancellation (Proposal 013)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/proposals/013_order_cancellation.sql') 'sql_013_order_cancellation.log'

  # 7. Apply Seller Fulfillment (Proposal 014)
  Write-Host "Applying Seller Fulfillment (Proposal 014)..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/proposals/014_seller_fulfillment.sql') 'sql_014_seller_fulfillment.log'

  # 8. Run Seller Fulfillment Test Suite
  Write-Host "Running Seller Fulfillment local test suite..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'seller_fulfillment_local_only.sql') 'sql_tests.log'

  # 9. Run Rollback & Recovery Test
  Write-Host "Running Proposal 014 rollback & recovery test..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'seller_fulfillment_rollback_local_only.sql') 'sql_rollback.log'

  # 10. Post-Rollback Re-run of Tests to Confirm Stability
  Write-Host "Re-running Seller Fulfillment test suite after recovery..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'seller_fulfillment_local_only.sql') 'sql_post_recovery_tests.log'

  # 11. Run Regression Suites (while database has no committed orders)
  Write-Host "Running Order Cancellation regression suite..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'order_cancellation_local_only.sql') 'sql_regression_cancellation.log'

  Write-Host "Running Order History regression suite..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'order_history_local_only.sql') 'sql_regression_order_history.log'

  Write-Host "Running Orders Foundation regression suite..."
  Invoke-FulfillSqlFile (Join-Path $PSScriptRoot 'orders_foundation_local_only.sql') 'sql_regression_orders_foundation.log'

  Write-Host "Running Cart regression suite..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/tests/cart_local_only.sql') 'sql_regression_cart.log'

  Write-Host "Running Address regression suite..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/tests/customer_addresses_local_only.sql') 'sql_regression_address.log'

  Write-Host "Running Checkout Quotes regression suite..."
  Invoke-FulfillSqlFile (Join-Path $ordersRoot 'supabase/tests/checkout_quotes_local_only.sql') 'sql_regression_quotes.log'

  # 12. Concurrency Race 1: Two overlapping seller status advances on same order
  Write-Host "Running Concurrency Race 1: Two overlapping seller status advancements..."
  $race1SetupSql = @'
  do $$
  declare
    v_u uuid := 'a0000000-0000-0000-0000-000000000001';
    v_seller uuid := 'c0000000-0000-0000-0000-000000000001';
    v_store text := '00000000-0000-0000-0000-000000000001';
    v_ord uuid := 'f1111111-0000-0000-0000-000000000001';
    v_q uuid := gen_random_uuid();
  begin
    insert into auth.users (id, email) values (v_u, 'customer.a@example.com'), (v_seller, 'seller.1@example.com') on conflict (id) do nothing;
    insert into public.profiles (id, display_name) values (v_u, 'Customer A'), (v_seller, 'Seller One') on conflict (id) do nothing;
    insert into public.stores (id, name, address) values (v_store, 'T. Nagar Silks', '12 Panagal Park') on conflict (id) do nothing;
    insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code)
    values ('a1111111-0000-0000-0000-000000000001', v_u, 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017')
    on conflict (id) do nothing;
    insert into public.store_staff (user_id, store_id, role, is_active) values (v_seller, v_store, 'manager', true) on conflict (user_id, store_id) do nothing;
    insert into public.products (id, name) values ('00000000-0000-0000-0000-000000000011', 'Silk Saree') on conflict (id) do nothing;
    insert into public.product_variants (id, product_id, size_label, color_name) values ('00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000011', 'Free Size', 'Crimson Red') on conflict (id) do nothing;
    insert into public.product_offers (id, store_id, product_id, price_paise, in_stock, stock_quantity) values ('00000000-0000-0000-0000-000000000001', v_store, '00000000-0000-0000-0000-000000000011', 200000, true, 10) on conflict (id) do update set stock_quantity = 10, in_stock = true;
    insert into public.offer_variant_stock (offer_id, product_id, variant_id, in_stock, stock_quantity) values ('00000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', true, 10) on conflict (offer_id, variant_id) do update set stock_quantity = 10, in_stock = true;

    insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at)
    values (v_q, v_u, gen_random_uuid(), 'fpsrace1', v_store, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h');

    insert into public.orders (id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise, stock_allocated, stock_restored, is_interstate)
    values (v_ord, 'MY-20261110-SRACE1', v_u, v_store, v_q, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false);

    insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
    values (gen_random_uuid(), v_ord, '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000001', 'Silk Saree', '5007', 1, 200000, 200000);

    insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
    values (v_ord, 'cash_on_delivery', 'pending_collection', 205000);
  end $$;
'@
  Invoke-FulfillScalar $race1SetupSql | Out-Null

  # Worker 1: Locks row, advances to confirmed, sleeps for 3 seconds before committing
  $worker1Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-1';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'c0000000-0000-0000-0000-000000000001', true);
  select public.order_seller_advance_status('f1111111-0000-0000-0000-000000000001', 'confirmed', 'Worker 1 advance');
  select pg_sleep(3);
  commit;
'@
  $worker1File = Join-Path $fulfillEvidence 'worker1.sql'
  Set-Content $worker1File $worker1Sql
  & docker cp $worker1File "${ContainerName}:/tmp/worker1.sql"

  # Worker 2: Concurrent advance on the exact same order
  $worker2Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-2';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'c0000000-0000-0000-0000-000000000001', true);
  select public.order_seller_advance_status('f1111111-0000-0000-0000-000000000001', 'confirmed', 'Worker 2 advance');
  commit;
'@
  $worker2File = Join-Path $fulfillEvidence 'worker2.sql'
  Set-Content $worker2File $worker2Sql
  & docker cp $worker2File "${ContainerName}:/tmp/worker2.sql"

  $dockerBin = (Get-Command docker).Source
  $proc1 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker1.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker1.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker1.err')

  # Wait for Worker 1 to reach pg_sleep
  $reachedSleep = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 100
    $state = Invoke-FulfillScalar "select count(*) from pg_stat_activity where application_name='myoon-fulfill-worker-1' and wait_event='PgSleep'"
    if ($state -eq '1') { $reachedSleep = $true; break }
  }
  if (-not $reachedSleep) { throw 'Worker 1 did not reach active sleep transaction' }

  # Launch Worker 2 while Worker 1 holds lock
  $proc2 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker2.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker2.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker2.err')

  # Verify Worker 2 is genuinely blocked waiting on Worker 1's lock
  $observedOverlap = $false
  for ($i = 0; $i -lt 25; $i++) {
    $blockedCount = Invoke-FulfillScalar "select count(*) from pg_stat_activity b where b.application_name='myoon-fulfill-worker-2' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-fulfill-worker-1' and a.pid=any(pg_blocking_pids(b.pid)))"
    if ($blockedCount -eq '1') { $observedOverlap = $true; break }
    Start-Sleep -Milliseconds 100
  }

  $proc1.WaitForExit(10000) | Out-Null
  $proc2.WaitForExit(10000) | Out-Null

  if (-not $observedOverlap) { throw 'Concurrency overlap 1 was not observed in pg_stat_activity' }
  Write-Host "PASS: Genuine concurrency overlap 1 observed: Worker 2 blocked on Worker 1's lock"

  $w1Out = Get-Content (Join-Path $fulfillEvidence 'worker1.out') -Raw
  $w2Out = Get-Content (Join-Path $fulfillEvidence 'worker2.out') -Raw

  if ($w1Out -notmatch '"status":\s*"SUCCESS"' -or $w1Out -notmatch '"order_status":\s*"confirmed"') {
    throw "Worker 1 did not return expected SUCCESS confirmed: $w1Out"
  }
  if ($w2Out -notmatch '"status":\s*"ALREADY_IN_TARGET_STATUS"' -or $w2Out -notmatch '"order_status":\s*"confirmed"') {
    throw "Worker 2 did not return expected idempotent ALREADY_IN_TARGET_STATUS: $w2Out"
  }
  Write-Host "PASS: Worker 1 advanced order to confirmed; Worker 2 safely returned ALREADY_IN_TARGET_STATUS without duplicate event"

  # Verify exactly 1 confirmed status event in database
  $eventsCount = Invoke-FulfillScalar "select count(*) from public.order_status_events where order_id='f1111111-0000-0000-0000-000000000001' and to_status='confirmed'"
  if ($eventsCount -ne '1') { throw "Expected exactly 1 confirmed event; found $eventsCount" }
  Write-Host "PASS: Database confirms exactly 1 confirmed audit event for Race 1"


  # 13. Concurrency Race 2: Seller holds lock and advances to confirmed; Customer attempts cancellation
  Write-Host "Running Concurrency Race 2: Seller advances status while Customer concurrently cancels..."
  $race2SetupSql = @'
  do $$
  declare
    v_u uuid := 'a0000000-0000-0000-0000-000000000001';
    v_store text := '00000000-0000-0000-0000-000000000001';
    v_ord uuid := 'f2222222-0000-0000-0000-000000000002';
    v_q uuid := gen_random_uuid();
  begin
    insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at)
    values (v_q, v_u, gen_random_uuid(), 'fpsrace2', v_store, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h');

    insert into public.orders (id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise, stock_allocated, stock_restored, is_interstate)
    values (v_ord, 'MY-20261110-SRACE2', v_u, v_store, v_q, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false);

    insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
    values (gen_random_uuid(), v_ord, '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000001', 'Silk Saree', '5007', 1, 200000, 200000);

    insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
    values (v_ord, 'cash_on_delivery', 'pending_collection', 205000);
  end $$;
'@
  Invoke-FulfillScalar $race2SetupSql | Out-Null

  # Worker 3 (Seller): advances to confirmed and holds lock for 3s
  $worker3Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-3';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'c0000000-0000-0000-0000-000000000001', true);
  select public.order_seller_advance_status('f2222222-0000-0000-0000-000000000002', 'confirmed', 'Seller confirms');
  select pg_sleep(3);
  commit;
'@
  $worker3File = Join-Path $fulfillEvidence 'worker3.sql'
  Set-Content $worker3File $worker3Sql
  & docker cp $worker3File "${ContainerName}:/tmp/worker3.sql"

  # Worker 4 (Customer): concurrently cancels order
  $worker4Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-4';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000001', true);
  select public.order_cancel('f2222222-0000-0000-0000-000000000002', 'Customer cancel request');
  commit;
'@
  $worker4File = Join-Path $fulfillEvidence 'worker4.sql'
  Set-Content $worker4File $worker4Sql
  & docker cp $worker4File "${ContainerName}:/tmp/worker4.sql"

  $proc3 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker3.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker3.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker3.err')

  # Wait for Worker 3 to reach pg_sleep
  $reachedSleep3 = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 100
    $state = Invoke-FulfillScalar "select count(*) from pg_stat_activity where application_name='myoon-fulfill-worker-3' and wait_event='PgSleep'"
    if ($state -eq '1') { $reachedSleep3 = $true; break }
  }
  if (-not $reachedSleep3) { throw 'Worker 3 did not reach active sleep transaction' }

  # Launch Worker 4 while Worker 3 holds lock
  $proc4 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker4.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker4.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker4.err')

  # Verify Worker 4 is blocked on Worker 3's lock
  $observedOverlap2 = $false
  for ($i = 0; $i -lt 25; $i++) {
    $blockedCount = Invoke-FulfillScalar "select count(*) from pg_stat_activity b where b.application_name='myoon-fulfill-worker-4' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-fulfill-worker-3' and a.pid=any(pg_blocking_pids(b.pid)))"
    if ($blockedCount -eq '1') { $observedOverlap2 = $true; break }
    Start-Sleep -Milliseconds 100
  }

  $proc3.WaitForExit(10000) | Out-Null
  $proc4.WaitForExit(10000) | Out-Null

  if (-not $observedOverlap2) { throw 'Concurrency overlap 2 was not observed in pg_stat_activity' }
  Write-Host "PASS: Genuine concurrency overlap 2 observed: Worker 4 blocked on Worker 3's lock"

  $w3Out = Get-Content (Join-Path $fulfillEvidence 'worker3.out') -Raw
  $w4Out = Get-Content (Join-Path $fulfillEvidence 'worker4.out') -Raw

  if ($w3Out -notmatch '"status":\s*"SUCCESS"') { throw "Worker 3 did not return SUCCESS: $w3Out" }
  if ($w4Out -notmatch '"status":\s*"CANCELLED"') { throw "Worker 4 did not cancel confirmed order: $w4Out" }
  Write-Host "PASS: Worker 3 confirmed order; Worker 4 unblocked and successfully cancelled confirmed order"


  # 14. Concurrency Race 3: Customer holds lock and cancels; Seller concurrently attempts advancement
  Write-Host "Running Concurrency Race 3: Customer cancels order while Seller concurrently advances..."
  $race3SetupSql = @'
  do $$
  declare
    v_u uuid := 'a0000000-0000-0000-0000-000000000001';
    v_store text := '00000000-0000-0000-0000-000000000001';
    v_ord uuid := 'f3333333-0000-0000-0000-000000000003';
    v_q uuid := gen_random_uuid();
  begin
    insert into public.checkout_quotes (id, user_id, request_id, canonical_fingerprint, store_id, address_id, destination_postal_code, destination_state_code, seller_state_code, is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise, quote_payload, expires_at, superseded_at)
    values (v_q, v_u, gen_random_uuid(), 'fpsrace3', v_store, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h');

    insert into public.orders (id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise, stock_allocated, stock_restored, is_interstate)
    values (v_ord, 'MY-20261110-SRACE3', v_u, v_store, v_q, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false);

    insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
    values (gen_random_uuid(), v_ord, '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000001', 'Silk Saree', '5007', 1, 200000, 200000);

    insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
    values (v_ord, 'cash_on_delivery', 'pending_collection', 205000);
  end $$;
'@
  Invoke-FulfillScalar $race3SetupSql | Out-Null

  # Worker 5 (Customer): cancels order and holds lock for 3s
  $worker5Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-5';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000001', true);
  select public.order_cancel('f3333333-0000-0000-0000-000000000003', 'Customer cancels first');
  select pg_sleep(3);
  commit;
'@
  $worker5File = Join-Path $fulfillEvidence 'worker5.sql'
  Set-Content $worker5File $worker5Sql
  & docker cp $worker5File "${ContainerName}:/tmp/worker5.sql"

  # Worker 6 (Seller): concurrently tries to advance status
  $worker6Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-fulfill-worker-6';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'c0000000-0000-0000-0000-000000000001', true);
  select public.order_seller_advance_status('f3333333-0000-0000-0000-000000000003', 'confirmed', 'Seller tries to confirm');
  commit;
'@
  $worker6File = Join-Path $fulfillEvidence 'worker6.sql'
  Set-Content $worker6File $worker6Sql
  & docker cp $worker6File "${ContainerName}:/tmp/worker6.sql"

  $proc5 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker5.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker5.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker5.err')

  # Wait for Worker 5 to reach pg_sleep
  $reachedSleep5 = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 100
    $state = Invoke-FulfillScalar "select count(*) from pg_stat_activity where application_name='myoon-fulfill-worker-5' and wait_event='PgSleep'"
    if ($state -eq '1') { $reachedSleep5 = $true; break }
  }
  if (-not $reachedSleep5) { throw 'Worker 5 did not reach active sleep transaction' }

  # Launch Worker 6 while Worker 5 holds lock
  $proc6 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker6.sql') -PassThru -RedirectStandardOutput (Join-Path $fulfillEvidence 'worker6.out') -RedirectStandardError (Join-Path $fulfillEvidence 'worker6.err')

  # Verify Worker 6 is blocked on Worker 5's lock
  $observedOverlap3 = $false
  for ($i = 0; $i -lt 25; $i++) {
    $blockedCount = Invoke-FulfillScalar "select count(*) from pg_stat_activity b where b.application_name='myoon-fulfill-worker-6' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-fulfill-worker-5' and a.pid=any(pg_blocking_pids(b.pid)))"
    if ($blockedCount -eq '1') { $observedOverlap3 = $true; break }
    Start-Sleep -Milliseconds 100
  }

  $proc5.WaitForExit(10000) | Out-Null
  $proc6.WaitForExit(10000) | Out-Null

  if (-not $observedOverlap3) { throw 'Concurrency overlap 3 was not observed in pg_stat_activity' }
  Write-Host "PASS: Genuine concurrency overlap 3 observed: Worker 6 blocked on Worker 5's lock"

  $w5Out = Get-Content (Join-Path $fulfillEvidence 'worker5.out') -Raw
  $w6Err = Get-Content (Join-Path $fulfillEvidence 'worker6.err') -Raw

  if ($w5Out -notmatch '"status":\s*"CANCELLED"') { throw "Worker 5 did not cancel order: $w5Out" }
  if ($w6Err -notmatch 'Cannot advance cancelled order' -and $w6Err -notmatch '40001') {
    throw "Worker 6 did not receive expected 40001 rejection: $w6Err"
  }
  Write-Host "PASS: Worker 5 cancelled order; Worker 6 safely unblocked and received 40001 rejection (Cannot advance cancelled order)"

  Write-Host "All local PostgreSQL 17 seller fulfillment checks passed successfully!"

} finally {
  Write-Host "Cleaning up disposable container $ContainerName..."
  & docker rm -f $ContainerName *> $null
}
