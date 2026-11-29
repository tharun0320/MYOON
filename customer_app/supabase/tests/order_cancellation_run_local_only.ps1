param([string]$ContainerName = ('myoon-cancel-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$ordersRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$cancelEvidence = Join-Path $ordersRoot 'artifacts/orders_cancellation'
New-Item -ItemType Directory -Force $cancelEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-cancel-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local cancellation container is allowed'
}

function Invoke-CancelDocker([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $cancelEvidence $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Invoke-CancelSqlFile([string]$File, [string]$LogName) {
  $ordersLeaf = Split-Path -Leaf $File
  Invoke-CancelDocker @('cp', $File, "${ContainerName}:/tmp/$ordersLeaf") 'sql_copy.log'
  $ordersPsqlArgs = @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($ordersLeaf -like '*_customer_addresses.sql' -or $ordersLeaf -like '*_cart.sql' -or $ordersLeaf -eq '010_checkout_quotes.sql' -or $ordersLeaf -eq '011_orders_foundation.sql' -or $ordersLeaf -eq '011_atomic_order_creation.sql' -or $ordersLeaf -eq '012_order_history_and_details.sql' -or $ordersLeaf -eq '013_order_cancellation.sql') {
    $ordersPsqlArgs += '-1'
  }
  $ordersPsqlArgs += @('-f', "/tmp/$ordersLeaf")
  Invoke-CancelDocker $ordersPsqlArgs $LogName
}

function Invoke-CancelScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $ordersResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $ordersResult" }
  return ($ordersResult -join "`n").Trim()
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
Invoke-CancelDocker @('run', '-d', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-cancel-only', 'public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $cancelReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $cancelReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $cancelReady) { throw 'Disposable local PostgreSQL did not become ready' }

  Invoke-CancelScalar 'select version()' | Out-File (Join-Path $cancelEvidence 'sql_version.log')

  # 1. Apply baseline migrations 001-006, 008, 009
  Write-Host "Applying baseline migrations 001-009..."
  $versionedMigrations = @(Get-ChildItem (Join-Path $ordersRoot 'supabase/migrations/*.sql') | Where-Object { $_.Name -notlike '*checkout_quotes.sql' } | Sort-Object Name)
  foreach ($migration in $versionedMigrations) {
    Invoke-CancelSqlFile $migration.FullName "sql_base_$($migration.BaseName).log"
  }

  # 2. Apply Checkout Quotes (Proposal 010)
  Write-Host "Applying Checkout Quotes (Proposal 010)..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/migrations/20261109122703_checkout_quotes.sql') 'sql_010_checkout_quotes.log'

  # 3. Apply Orders Foundation (Proposal 011)
  Write-Host "Applying Orders Foundation (Proposal 011)..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/proposals/011_orders_foundation.sql') 'sql_011_orders_foundation.log'

  # 4. Apply Atomic Order Creation (Step 3)
  Write-Host "Applying Atomic Order Creation (Proposal 011b)..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/proposals/011_atomic_order_creation.sql') 'sql_011_atomic_creation.log'

  # 5. Apply Order History & Details (Proposal 012)
  Write-Host "Applying Order History & Details (Proposal 012)..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/proposals/012_order_history_and_details.sql') 'sql_012_order_history.log'

  # 6. Apply Order Cancellation (Proposal 013)
  Write-Host "Applying Order Cancellation (Proposal 013)..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/proposals/013_order_cancellation.sql') 'sql_013_order_cancellation.log'

  # 7. Run Order Cancellation Test Suite
  Write-Host "Running Order Cancellation local test suite..."
  Invoke-CancelSqlFile (Join-Path $PSScriptRoot 'order_cancellation_local_only.sql') 'sql_tests.log'

  # 8. Run Rollback & Recovery Test
  Write-Host "Running Proposal 013 rollback & recovery test..."
  Invoke-CancelSqlFile (Join-Path $PSScriptRoot 'order_cancellation_rollback_local_only.sql') 'sql_rollback.log'

  # 9. Post-Rollback Re-run of Tests to Confirm Stability
  Write-Host "Re-running Order Cancellation test suite after recovery..."
  Invoke-CancelSqlFile (Join-Path $PSScriptRoot 'order_cancellation_local_only.sql') 'sql_post_recovery_tests.log'

  # 10. Run Regression Suites (while database has no committed orders)
  Write-Host "Running Order History regression suite..."
  Invoke-CancelSqlFile (Join-Path $PSScriptRoot 'order_history_local_only.sql') 'sql_regression_order_history.log'

  Write-Host "Running Orders Foundation regression suite..."
  Invoke-CancelSqlFile (Join-Path $PSScriptRoot 'orders_foundation_local_only.sql') 'sql_regression_orders_foundation.log'

  Write-Host "Running Cart regression suite..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/tests/cart_local_only.sql') 'sql_regression_cart.log'

  Write-Host "Running Address regression suite..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/tests/customer_addresses_local_only.sql') 'sql_regression_address.log'

  Write-Host "Running Checkout Quotes regression suite..."
  Invoke-CancelSqlFile (Join-Path $ordersRoot 'supabase/tests/checkout_quotes_local_only.sql') 'sql_regression_quotes.log'

  # 11. Concurrency Race 1: Genuine overlapping PostgreSQL sessions for concurrent cancellation
  Write-Host "Running Concurrency Race 1: Two overlapping cancellation requests..."
  $race1SetupSql = @'
  do $$
  declare
    v_u uuid := 'a0000000-0000-0000-0000-000000000001';
    v_seller uuid := 'c0000000-0000-0000-0000-000000000001';
    v_store text := '00000000-0000-0000-0000-000000000001';
    v_ord uuid := 'c1111111-0000-0000-0000-000000000001';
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
    values (v_q, v_u, gen_random_uuid(), 'fprace1', v_store, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h');

    insert into public.orders (id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise, stock_allocated, stock_restored, is_interstate)
    values (v_ord, 'MY-20261110-RACE01', v_u, v_store, v_q, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false);

    insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
    values (gen_random_uuid(), v_ord, '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000001', 'Silk Saree', '5007', 1, 200000, 200000);

    insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
    values (v_ord, 'cash_on_delivery', 'pending_collection', 205000);
  end $$;
'@
  Invoke-CancelScalar $race1SetupSql | Out-Null

  # Worker 1: Locks row and sleeps for 3 seconds before committing
  $worker1Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-cancel-worker-1';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000001', true);
  select public.order_cancel('c1111111-0000-0000-0000-000000000001', 'Worker 1 cancel');
  select pg_sleep(3);
  commit;
'@
  $worker1File = Join-Path $cancelEvidence 'worker1.sql'
  Set-Content $worker1File $worker1Sql
  & docker cp $worker1File "${ContainerName}:/tmp/worker1.sql"

  # Worker 2: Concurrent cancel on the exact same order
  $worker2Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-cancel-worker-2';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000001', true);
  select public.order_cancel('c1111111-0000-0000-0000-000000000001', 'Worker 2 cancel');
  commit;
'@
  $worker2File = Join-Path $cancelEvidence 'worker2.sql'
  Set-Content $worker2File $worker2Sql
  & docker cp $worker2File "${ContainerName}:/tmp/worker2.sql"

  $dockerBin = (Get-Command docker).Source
  $proc1 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker1.sql') -PassThru -RedirectStandardOutput (Join-Path $cancelEvidence 'worker1.out') -RedirectStandardError (Join-Path $cancelEvidence 'worker1.err')

  # Wait for Worker 1 to reach pg_sleep
  $reachedSleep = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 100
    $state = Invoke-CancelScalar "select count(*) from pg_stat_activity where application_name='myoon-cancel-worker-1' and wait_event='PgSleep'"
    if ($state -eq '1') { $reachedSleep = $true; break }
  }
  if (-not $reachedSleep) { throw 'Worker 1 did not reach active sleep transaction' }

  # Launch Worker 2 while Worker 1 holds lock
  $proc2 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker2.sql') -PassThru -RedirectStandardOutput (Join-Path $cancelEvidence 'worker2.out') -RedirectStandardError (Join-Path $cancelEvidence 'worker2.err')

  # Verify Worker 2 is genuinely blocked waiting on Worker 1's lock
  $observedOverlap = $false
  for ($i = 0; $i -lt 25; $i++) {
    $blockedCount = Invoke-CancelScalar "select count(*) from pg_stat_activity b where b.application_name='myoon-cancel-worker-2' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-cancel-worker-1' and a.pid=any(pg_blocking_pids(b.pid)))"
    if ($blockedCount -eq '1') { $observedOverlap = $true; break }
    Start-Sleep -Milliseconds 100
  }

  $proc1.WaitForExit(10000) | Out-Null
  $proc2.WaitForExit(10000) | Out-Null

  if (-not $observedOverlap) { throw 'Concurrency overlap was not observed in pg_stat_activity' }
  Write-Host "PASS: Genuine concurrency overlap observed: Worker 2 blocked on Worker 1's lock"

  $w1Out = Get-Content (Join-Path $cancelEvidence 'worker1.out') -Raw
  $w2Out = Get-Content (Join-Path $cancelEvidence 'worker2.out') -Raw

  if ($w1Out -notmatch '"status":\s*"CANCELLED"' -or $w1Out -notmatch '"stock_restored":\s*true') {
    throw "Worker 1 did not return expected cancellation: $w1Out"
  }
  if ($w2Out -notmatch '"status":\s*"ALREADY_CANCELLED"' -or $w2Out -notmatch '"stock_restored":\s*false') {
    throw "Worker 2 did not return expected idempotent ALREADY_CANCELLED: $w2Out"
  }
  Write-Host "PASS: Worker 1 cancelled with stock_restored = true; Worker 2 safely returned ALREADY_CANCELLED with stock_restored = false"

  # Verify exactly-once stock restoration in database
  $eventsCount = Invoke-CancelScalar "select count(*) from public.order_status_events where order_id='c1111111-0000-0000-0000-000000000001' and to_status='cancelled'"
  if ($eventsCount -ne '1') { throw "Expected exactly 1 cancellation event; found $eventsCount" }
  Write-Host "PASS: Database confirms exactly 1 cancellation event and exactly-once stock restoration"

  # 12. Concurrency Race 2: Cancellation vs. Status Advancement
  Write-Host "Running Concurrency Race 2: Cancellation vs. order status advancement..."
  $race2SetupSql = @'
  do $$
  declare
    v_u uuid := 'a0000000-0000-0000-0000-000000000001';
    v_seller uuid := 'c0000000-0000-0000-0000-000000000001';
    v_store text := '00000000-0000-0000-0000-000000000001';
    v_ord uuid := 'c2222222-0000-0000-0000-000000000002';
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
    values (v_q, v_u, gen_random_uuid(), 'fprace2', v_store, 'a1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h');

    insert into public.orders (id, order_reference, user_id, store_id, quote_id, request_id, order_status, fulfillment_method, store_name, store_address, recipient_name, contact_mobile, address_line1, city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise, total_payable_paise, stock_allocated, stock_restored, is_interstate)
    values (v_ord, 'MY-20261110-RACE02', v_u, v_store, v_q, gen_random_uuid(), 'placed', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 North Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false);

    insert into public.order_items (id, order_id, product_id, variant_id, offer_id, product_name, hsn_code, quantity, unit_price_paise, line_total_paise)
    values (gen_random_uuid(), v_ord, '00000000-0000-0000-0000-000000000011', '00000000-0000-0000-0000-000000000021', '00000000-0000-0000-0000-000000000001', 'Silk Saree', '5007', 1, 200000, 200000);

    insert into public.order_payments (order_id, payment_method, payment_status, amount_paise)
    values (v_ord, 'cash_on_delivery', 'pending_collection', 205000);
  end $$;

  create or replace function orders_private.test_advance_to_packing(p_order_id uuid)
  returns text
  language plpgsql
  security definer
  set search_path = public, pg_temp
  as $fn$
  declare
    v_st text;
  begin
    select order_status into v_st from public.orders where id = p_order_id for update;
    if v_st in ('placed', 'confirmed') then
      update public.orders set order_status = 'packing' where id = p_order_id;
      return 'ADVANCED_TO_PACKING';
    else
      return 'ABORTED_ADVANCEMENT_STATUS_' || v_st;
    end if;
  end;
  $fn$;
  grant execute on function orders_private.test_advance_to_packing(uuid) to authenticated;
'@
  Invoke-CancelScalar $race2SetupSql | Out-Null

  # Worker 3 (Customer): cancels order and holds lock for 3s
  $worker3Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-cancel-worker-3';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0000-000000000001', true);
  select public.order_cancel('c2222222-0000-0000-0000-000000000002', 'Customer cancel before packing');
  select pg_sleep(3);
  commit;
'@
  $worker3File = Join-Path $cancelEvidence 'worker3.sql'
  Set-Content $worker3File $worker3Sql
  & docker cp $worker3File "${ContainerName}:/tmp/worker3.sql"

  # Worker 4 (Seller): tries to advance order to packing
  $worker4Sql = @'
  \set ON_ERROR_STOP on
  begin;
  set application_name='myoon-cancel-worker-4';
  set local role authenticated;
  select set_config('request.jwt.claim.sub', 'c0000000-0000-0000-0000-000000000001', true);
  select orders_private.test_advance_to_packing('c2222222-0000-0000-0000-000000000002');
  commit;
'@
  $worker4File = Join-Path $cancelEvidence 'worker4.sql'
  Set-Content $worker4File $worker4Sql
  & docker cp $worker4File "${ContainerName}:/tmp/worker4.sql"

  $proc3 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker3.sql') -PassThru -RedirectStandardOutput (Join-Path $cancelEvidence 'worker3.out') -RedirectStandardError (Join-Path $cancelEvidence 'worker3.err')

  # Wait for Worker 3 to reach pg_sleep
  $reachedSleep3 = $false
  for ($i = 0; $i -lt 30; $i++) {
    Start-Sleep -Milliseconds 100
    $state = Invoke-CancelScalar "select count(*) from pg_stat_activity where application_name='myoon-cancel-worker-3' and wait_event='PgSleep'"
    if ($state -eq '1') { $reachedSleep3 = $true; break }
  }
  if (-not $reachedSleep3) { throw 'Worker 3 did not reach active sleep transaction' }

  # Launch Worker 4 while Worker 3 holds lock
  $proc4 = Start-Process $dockerBin -ArgumentList @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-f', '/tmp/worker4.sql') -PassThru -RedirectStandardOutput (Join-Path $cancelEvidence 'worker4.out') -RedirectStandardError (Join-Path $cancelEvidence 'worker4.err')

  # Verify Worker 4 is blocked on Worker 3's lock
  $observedOverlap2 = $false
  for ($i = 0; $i -lt 25; $i++) {
    $blockedCount = Invoke-CancelScalar "select count(*) from pg_stat_activity b where b.application_name='myoon-cancel-worker-4' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-cancel-worker-3' and a.pid=any(pg_blocking_pids(b.pid)))"
    if ($blockedCount -eq '1') { $observedOverlap2 = $true; break }
    Start-Sleep -Milliseconds 100
  }

  $proc3.WaitForExit(10000) | Out-Null
  $proc4.WaitForExit(10000) | Out-Null

  if (-not $observedOverlap2) { throw 'Concurrency overlap 2 was not observed in pg_stat_activity' }
  Write-Host "PASS: Genuine concurrency overlap 2 observed: Worker 4 blocked on Worker 3's lock"

  $w4Out = Get-Content (Join-Path $cancelEvidence 'worker4.out') -Raw
  if ($w4Out -notmatch 'ABORTED_ADVANCEMENT_STATUS_cancelled') {
    throw "Worker 4 did not detect cancelled status upon unblocking: $w4Out"
  }
  Write-Host "PASS: Worker 4 safely detected cancelled status upon unblocking and aborted advancement"

  Write-Host "All local PostgreSQL 17 checks passed successfully!"

} finally {
  Write-Host "Cleaning up disposable container $ContainerName..."
  & docker rm -f $ContainerName *> $null
}
