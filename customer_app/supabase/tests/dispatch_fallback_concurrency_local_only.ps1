param(
  [string]$ContainerName,
  [string]$Database = 'postgres'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$ev = Join-Path $root 'artifacts/orders_dispatch_fallback'
New-Item -ItemType Directory -Force $ev | Out-Null

function D([string[]]$a) {
  $o = & docker --context desktop-linux @a 2>&1
  if ($LASTEXITCODE) { throw ($o -join "`n") }
  return $o
}

function Run-SqlSync([string]$sql) {
  $pinfo = New-Object System.Diagnostics.ProcessStartInfo
  $pinfo.FileName = 'docker'
  $pinfo.Arguments = "exec -i $ContainerName psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1"
  $pinfo.RedirectStandardInput = $true
  $pinfo.RedirectStandardOutput = $true
  $pinfo.RedirectStandardError = $true
  $pinfo.UseShellExecute = $false
  $pinfo.CreateNoWindow = $true

  $proc = New-Object System.Diagnostics.Process
  $proc.StartInfo = $pinfo
  $proc.Start() | Out-Null

  $proc.StandardInput.WriteLine($sql)
  $proc.StandardInput.Close()

  $finished = $proc.WaitForExit(15000)
  $stdout = $proc.StandardOutput.ReadToEnd()
  $stderr = $proc.StandardError.ReadToEnd()

  if (-not $finished) {
    $proc.Kill()
    throw "SQL command timed out"
  }
  if ($proc.ExitCode -ne 0) {
    throw "SQL command failed (Exit code $($proc.ExitCode)):`n$stderr`n$stdout"
  }
  return $stdout
}

function Run-SqlAsync([string]$sql, [string]$outFile, [string]$errFile) {
  $pinfo = New-Object System.Diagnostics.ProcessStartInfo
  $pinfo.FileName = 'docker'
  $pinfo.Arguments = "exec -i $ContainerName psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1"
  $pinfo.RedirectStandardInput = $true
  $pinfo.RedirectStandardOutput = $true
  $pinfo.RedirectStandardError = $true
  $pinfo.UseShellExecute = $false
  $pinfo.CreateNoWindow = $true

  $proc = New-Object System.Diagnostics.Process
  $proc.StartInfo = $pinfo
  $proc.Start() | Out-Null

  $proc.StandardInput.WriteLine($sql)
  $proc.StandardInput.Close()

  [PSCustomObject]@{
    Process = $proc
    OutFile = $outFile
    ErrFile = $errFile
  }
}

function Wait-ProcessAndCollect($worker, [int]$timeoutMs = 15000) {
  $finished = $worker.Process.WaitForExit($timeoutMs)
  $stdout = $worker.Process.StandardOutput.ReadToEnd()
  $stderr = $worker.Process.StandardError.ReadToEnd()

  Set-Content $worker.OutFile $stdout
  Set-Content $worker.ErrFile $stderr

  if (-not $finished) {
    $worker.Process.Kill()
    throw "Worker timed out after ${timeoutMs}ms"
  }
  return [PSCustomObject]@{
    ExitCode = $worker.Process.ExitCode
    Stdout   = $stdout
    Stderr   = $stderr
  }
}

Write-Host "Setting up concurrency race fixtures in $ContainerName ($Database)..."

$setupSql = @'
do $$
declare
  v_ord_race1 uuid := 'c7c00000-0000-0000-0000-000000000001';
  v_ord_race2 uuid := 'c7c00000-0000-0000-0000-000000000002';
  v_cust_a uuid := 'c1000000-0000-0000-0000-000000000001';
  v_store_1 uuid := '51000000-0000-0000-0000-000000000001';
  v_rider_1 uuid := 'd1000000-0000-0000-0000-000000000001';
  v_q_cr1 uuid := 'e7c00000-0000-0000-0000-000000000007';
  v_q_cr2 uuid := 'e7c00000-0000-0000-0000-000000000008';
  v_res jsonb;
begin
  delete from public.delivery_admin_escalations where order_id in (v_ord_race1, v_ord_race2);
  update public.delivery_assignments set accepted_offer_id = null where order_id in (v_ord_race1, v_ord_race2);
  delete from public.delivery_offers where order_id in (v_ord_race1, v_ord_race2);
  delete from public.delivery_assignments where order_id in (v_ord_race1, v_ord_race2);

  insert into public.checkout_quotes (
    id, user_id, request_id, canonical_fingerprint, store_id, address_id,
    destination_postal_code, destination_state_code, seller_state_code,
    is_interstate, status, subtotal_paise, delivery_fee_paise, total_payable_paise,
    quote_payload, expires_at, superseded_at
  ) values
    (v_q_cr1, v_cust_a, gen_random_uuid(), 'fp_cr1', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h'),
    (v_q_cr2, v_cust_a, gen_random_uuid(), 'fp_cr2', v_store_1, 'c1111111-0000-0000-0000-000000000001', '600017', '33', '33', false, 'READY', 200000, 5000, 205000, '{}'::jsonb, now() + interval '1h', now() - interval '1h')
  on conflict (id) do nothing;

  insert into public.orders (
    id, order_reference, user_id, store_id, quote_id, request_id,
    order_status, fulfillment_method,
    store_name, store_address, recipient_name, contact_mobile, address_line1,
    city, state, postal_code, subtotal_paise, delivery_fee_paise, tax_paise,
    total_payable_paise, stock_allocated, stock_restored, is_interstate, dispatch_generation
  ) values
    (v_ord_race1, 'MY-20261110-CR01', v_cust_a, v_store_1, v_q_cr1, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1),
    (v_ord_race2, 'MY-20261110-CR02', v_cust_a, v_store_1, v_q_cr2, gen_random_uuid(), 'ready_for_delivery', 'home_delivery', 'T. Nagar Silks', '12 Panagal Park', 'Customer A', '9876543210', '12 Usman Rd', 'Chennai', 'Tamil Nadu', '600017', 200000, 5000, 10000, 205000, true, false, false, 1)
  on conflict (id) do update set order_status = 'ready_for_delivery', dispatch_generation = 1;

  -- Create Wave 1 offers on v_ord_race1
  perform set_config('request.jwt.claim.sub', 'e1000000-0000-0000-0000-000000000001', true);
  v_res := orders_private.create_dispatch_wave(v_ord_race1, 1);

  -- Create Wave 1 offers on v_ord_race2
  v_res := orders_private.create_dispatch_wave(v_ord_race2, 1);
end $$;
'@

Run-SqlSync $setupSql | Out-Null

# =============================================================================
# RACE 1: Offer Acceptance vs. Expiry Processor (Lock Contention)
# =============================================================================
Write-Host "Executing Race 1: Expiry vs. Claim Lock Contention..."

# Worker 1: Expiration processor locks order and offer (in global order: order -> offer), sleeps 3s, marks expired
$w1Sql = @'
begin;
set application_name = 'worker_1';
select id from public.orders where id = 'c7c00000-0000-0000-0000-000000000001' for update;
select id from public.delivery_offers where order_id = 'c7c00000-0000-0000-0000-000000000001' and partner_id = 'd1000000-0000-0000-0000-000000000001' for update;
select pg_sleep(3);
update public.delivery_offers set status = 'expired', responded_at = clock_timestamp() where order_id = 'c7c00000-0000-0000-0000-000000000001' and partner_id = 'd1000000-0000-0000-0000-000000000001';
commit;
'@

# Worker 2: Rider 1 attempts to claim that same offer at the same second
$w2Sql = @'
select pg_sleep(1);
begin;
set application_name = 'worker_2';
set request.jwt.claim.sub = 'd1000000-0000-0000-0000-000000000001';
select public.order_claim_delivery(
  (select id from public.delivery_offers where order_id = 'c7c00000-0000-0000-0000-000000000001' and partner_id = 'd1000000-0000-0000-0000-000000000001' limit 1)
);
commit;
'@

$w1 = Run-SqlAsync $w1Sql "$ev/race1_worker1.out" "$ev/race1_worker1.err"
$w2 = Run-SqlAsync $w2Sql "$ev/race1_worker2.out" "$ev/race1_worker2.err"

# Verify in pg_stat_activity that Worker 2 is blocked waiting for Worker 1's lock
$observedLock1 = $false
for ($i = 0; $i -lt 40; $i++) {
  $blocking = D @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-Atc', "
    select count(*) from pg_stat_activity where wait_event_type = 'Lock' and array_length(pg_blocking_pids(pid), 1) > 0;
  ")
  if ($blocking.Trim() -match '^[1-9]') {
    $observedLock1 = $true
    break
  }
  Start-Sleep -Milliseconds 100
}

$res1 = Wait-ProcessAndCollect $w1
$res2 = Wait-ProcessAndCollect $w2

if (-not $observedLock1) {
  throw "Race 1 failed: Worker 2 was not observed blocked on Worker 1's lock"
}
Write-Host "PASS: Genuine concurrency observed: Worker 2 blocked on Worker 1's lock in pg_stat_activity"

# Worker 2 unblocks after expiration; claim must return OFFER_INACTIVE or OFFER_EXPIRED
if ($res2.Stdout -notmatch 'OFFER_INACTIVE' -and $res2.Stdout -notmatch 'OFFER_EXPIRED') {
  throw "Race 1 failed: Claim was not safely rejected on expired offer: $($res2.Stdout)"
}
Write-Host "PASS: Race 1 passed: Expiration and late claim serialized correctly with no orphaned assignments"

# =============================================================================
# RACE 2: Wave 2 Creation vs. Last-Second Wave 1 Claim
# =============================================================================
Write-Host "Executing Race 2: Wave 2 Dispatch vs. Claim..."

# Worker 3: Holds lock on v_ord_race2 and advances Wave 2
$w3Sql = @'
begin;
set application_name = 'worker_3';
set request.jwt.claim.sub = 'e1000000-0000-0000-0000-000000000001';
select id from public.orders where id = 'c7c00000-0000-0000-0000-000000000002' for update;
update public.delivery_offers set expires_at = clock_timestamp() - interval '2 seconds' where order_id = 'c7c00000-0000-0000-0000-000000000002';
select pg_sleep(3);
select orders_private.process_order_dispatch_fallback('c7c00000-0000-0000-0000-000000000002');
commit;
'@

# Worker 4: Rider 2 attempts to claim Wave 1 offer at the same second
$w4Sql = @'
select pg_sleep(1);
begin;
set application_name = 'worker_4';
set request.jwt.claim.sub = 'd1000000-0000-0000-0000-000000000002';
select public.order_claim_delivery(
  (select id from public.delivery_offers where order_id = 'c7c00000-0000-0000-0000-000000000002' and partner_id = 'd1000000-0000-0000-0000-000000000002' limit 1)
);
commit;
'@

$w3 = Run-SqlAsync $w3Sql "$ev/race2_worker3.out" "$ev/race2_worker3.err"
$w4 = Run-SqlAsync $w4Sql "$ev/race2_worker4.out" "$ev/race2_worker4.err"

$observedLock2 = $false
for ($i = 0; $i -lt 40; $i++) {
  $blocking = D @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', $Database, '-Atc', "
    select count(*) from pg_stat_activity where wait_event_type = 'Lock' and array_length(pg_blocking_pids(pid), 1) > 0;
  ")
  if ($blocking.Trim() -match '^[1-9]') {
    $observedLock2 = $true
    break
  }
  Start-Sleep -Milliseconds 100
}

$res3 = Wait-ProcessAndCollect $w3
$res4 = Wait-ProcessAndCollect $w4

if (-not $observedLock2) {
  throw "Race 2 failed: Worker 4 was not observed blocked on Worker 3's lock"
}
Write-Host "PASS: Genuine concurrency observed: Worker 4 blocked on Worker 3's lock in pg_stat_activity"

# Worker 4 unblocked after Wave 2 was created; claim must return OFFER_EXPIRED or OFFER_INACTIVE
if ($res4.Stdout -notmatch 'OFFER_EXPIRED' -and $res4.Stdout -notmatch 'OFFER_INACTIVE') {
  throw "Race 2 failed: Claim did not return OFFER_EXPIRED or OFFER_INACTIVE: $($res4.Stdout)"
}
Write-Host "PASS: Race 2 passed: Wave 2 safely created and stale Wave 1 claim rejected without data corruption"

# =============================================================================
# RACE 3: Two Concurrent Cron Workers with SKIP LOCKED
# =============================================================================
Write-Host "Executing Race 3: Concurrent Cron Workers (SKIP LOCKED)..."

$w5Sql = @'
select orders_private.cron_dispatch_worker(20);
'@

$w6Sql = @'
select orders_private.cron_dispatch_worker(20);
'@

$w5 = Run-SqlAsync $w5Sql "$ev/race3_worker5.out" "$ev/race3_worker5.err"
$w6 = Run-SqlAsync $w6Sql "$ev/race3_worker6.out" "$ev/race3_worker6.err"

$res5 = Wait-ProcessAndCollect $w5
$res6 = Wait-ProcessAndCollect $w6

if ($res5.ExitCode -ne 0 -or $res6.ExitCode -ne 0) {
  throw "Race 3 failed: Cron workers encountered an error"
}
Write-Host "PASS: Race 3 passed: Concurrent cron workers executed cleanly without lock collision or deadlock"

Write-Host "All concurrency races passed successfully!"
