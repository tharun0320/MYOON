param(
  [string]$Database = 'postgres'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$ev = Join-Path $root 'artifacts/online_payments'
New-Item -ItemType Directory -Force $ev | Out-Null

if (!(Test-Path "$ev/container.txt")) {
  throw "container.txt not found. Initialize container first."
}
$c = (Get-Content "$ev/container.txt").Trim()

Write-Host "=========================================================="
Write-Host "MYOON Payments Phase P4A: Genuine Concurrency Test Suite"
Write-Host "Target container: $c (network-none, unix socket)"
Write-Host "=========================================================="

function Exec-Sql([string]$sql) {
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -Atc $sql 2>&1
  if ($LASTEXITCODE) { throw ($out -join "`n") }
  return ($out -join "`n")
}

# Apply Proposal 022 first
Write-Host "Applying Proposal 022 (Cashfree Hardening)..."
& docker --context desktop-linux cp "$root/supabase/proposals/022_online_payments_cashfree_hardening.sql" "${c}:/tmp/p022.sql"
Exec-Sql "\i /tmp/p022.sql" | Out-Null
Write-Host "Proposal 022 applied successfully."

function Reset-TestState([int]$stock = 1) {
  $sql = @"
begin;
truncate public.orders cascade;
truncate public.payment_attempts cascade;
delete from public.cart_lines;
delete from public.customer_carts;

update public.product_offers set stock_quantity = $stock, in_stock = true where id = 'gate-c-010-offer';

-- User A Address & Cart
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

-- User B Address & Cart
insert into public.customer_addresses (
  id, user_id, recipient_name, contact_mobile, line1, line2, city, state, postal_code, label, is_default
) values (
  'c0100000-0000-4000-8000-000000000088', '00000000-0000-0000-0000-00000000ad78',
  'User B', '9888888888', 'Line 1', null, 'Chennai', 'Tamil Nadu', '600018', 'home', true
) on conflict (id) do nothing;

insert into public.customer_carts (id, user_id, store_id)
values ('c0100000-0000-4000-8000-000000000089', '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-store')
on conflict (id) do nothing;

insert into public.cart_lines (id, cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise)
values ('c0100000-0000-4000-8000-000000000090', 'c0100000-0000-4000-8000-000000000089',
        '00000000-0000-0000-0000-00000000ad78', 'gate-c-010-offer', 'gate-c-010-product', null, 1, 150000)
on conflict (id) do nothing;

commit;
"@
  Exec-Sql $sql | Out-Null
}

# -----------------------------------------------------------------------------
# Concurrency Test 1: Overlapping Session Contention (Online Reservation vs COD)
# -----------------------------------------------------------------------------
Write-Host "`n--- Concurrency Test 1: Online Reservation vs COD for Final Item ---"
Reset-TestState 1

$session1Script = @"
\set ON_ERROR_STOP on
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

do `$body`$
declare
  q jsonb;
  att jsonb;
begin
  q := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid());
  att := public.payment_attempt_create((q->>'quote_id')::uuid, gen_random_uuid(), 'cashfree');
end `$body`$;

-- Hold lock with sleep to force genuine session overlap
select pg_backend_pid() as session1_pid, clock_timestamp() as start_sleep, pg_sleep(1.5), clock_timestamp() as end_sleep;
commit;
"@

$session2Script = @"
\set ON_ERROR_STOP on
-- Session 2 starts while Session 1 is sleeping
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);

do `$body`$
declare
  q_b jsonb;
  res jsonb;
begin
  q_b := public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000088', gen_random_uuid());
  -- This MUST block on Session 1 lock, then fail with 22023 because stock is 1 - 1 = 0
  res := public.order_create_cod((q_b->>'quote_id')::uuid, gen_random_uuid());
end `$body`$;
commit;
"@

Set-Content -Path "$ev/c1_sess1.sql" -Value $session1Script
Set-Content -Path "$ev/c1_sess2.sql" -Value $session2Script
& docker --context desktop-linux cp "$ev/c1_sess1.sql" "${c}:/tmp/c1_sess1.sql"
& docker --context desktop-linux cp "$ev/c1_sess2.sql" "${c}:/tmp/c1_sess2.sql"

$job1 = Start-ThreadJob {
  param($c, $Database)
  $t1 = Get-Date
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/c1_sess1.sql 2>&1
  $t2 = Get-Date
  return [PSCustomObject]@{ Session = 1; Start = $t1; End = $t2; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

# Start Session 2 with 300ms delay to ensure Session 1 has started transaction and holds lock
Start-Sleep -Milliseconds 300

$job2 = Start-ThreadJob {
  param($c, $Database)
  $t1 = Get-Date
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/c1_sess2.sql 2>&1
  $t2 = Get-Date
  return [PSCustomObject]@{ Session = 2; Start = $t1; End = $t2; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

$r1 = Receive-Job $job1 -Wait
$r2 = Receive-Job $job2 -Wait

Write-Host "Session 1 (Online): Start $($r1.Start.ToString('HH:mm:ss.fff')), End $($r1.End.ToString('HH:mm:ss.fff')), ExitCode: $($r1.ExitCode)"
Write-Host "Session 2 (COD):    Start $($r2.Start.ToString('HH:mm:ss.fff')), End $($r2.End.ToString('HH:mm:ss.fff')), ExitCode: $($r2.ExitCode)"

if ($r1.ExitCode -ne 0) { throw "Session 1 failed unexpectedly: $($r1.Output)" }
if ($r2.ExitCode -eq 0) { throw "Session 2 should have failed due to active reservation, but succeeded!" }
if ($r2.Output -notmatch '22023|Verified numeric inventory required') {
  throw "Session 2 failed with unexpected error: $($r2.Output)"
}
if ($r2.Start -gt $r1.End) { throw "Transactions did not genuinely overlap in time!" }

Write-Host "PASS: Genuine concurrency contention verified. Session 2 blocked on Session 1 and was rejected with 22023."

# -----------------------------------------------------------------------------
# Concurrency Test 2: Two Simultaneous Online Checkouts for Final Item
# -----------------------------------------------------------------------------
Write-Host "`n--- Concurrency Test 2: Two Simultaneous Online Reservations for 1 Item ---"
Reset-TestState 1

$onlineAScript = @"
\set ON_ERROR_STOP on
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);
select public.payment_attempt_create((public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid())->>'quote_id')::uuid, gen_random_uuid(), 'cashfree');
commit;
"@

$onlineBScript = @"
\set ON_ERROR_STOP on
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad78', true);
select public.payment_attempt_create((public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000088', gen_random_uuid())->>'quote_id')::uuid, gen_random_uuid(), 'cashfree');
commit;
"@

Set-Content -Path "$ev/c2_userA.sql" -Value $onlineAScript
Set-Content -Path "$ev/c2_userB.sql" -Value $onlineBScript
& docker --context desktop-linux cp "$ev/c2_userA.sql" "${c}:/tmp/c2_userA.sql"
& docker --context desktop-linux cp "$ev/c2_userB.sql" "${c}:/tmp/c2_userB.sql"

$jobA = Start-ThreadJob {
  param($c, $Database)
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/c2_userA.sql 2>&1
  return [PSCustomObject]@{ User = 'A'; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

$jobB = Start-ThreadJob {
  param($c, $Database)
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/c2_userB.sql 2>&1
  return [PSCustomObject]@{ User = 'B'; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

$resA = Receive-Job $jobA -Wait
$resB = Receive-Job $jobB -Wait

Write-Host "User A Result ExitCode: $($resA.ExitCode)"
Write-Host "User B Result ExitCode: $($resB.ExitCode)"

$successCount = 0
if ($resA.ExitCode -eq 0) { $successCount++ }
if ($resB.ExitCode -eq 0) { $successCount++ }

if ($successCount -ne 1) {
  throw "Expected exactly 1 successful reservation, but got $successCount! UserA: $($resA.Output); UserB: $($resB.Output)"
}

$activeRes = Exec-Sql "select count(*) from orders_private.stock_reservations where not released and not committed;"
if ($activeRes.Trim() -ne '1') {
  throw "Expected exactly 1 active reservation in database, got: $activeRes"
}
Write-Host "PASS: Exactly 1 online reservation succeeded out of 2 simultaneous requests."

# -----------------------------------------------------------------------------
# Concurrency Test 3: Duplicate Concurrent Payment Reconciliation Race
# -----------------------------------------------------------------------------
Write-Host "`n--- Concurrency Test 3: Duplicate Concurrent Webhook Reconciliation Race ---"
Reset-TestState 5

$setupRecon = @"
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000ad77', true);

create temp table _recon_init on commit drop as
select (att->>'attempt_id')::uuid as att_id, (q->'pricing'->>'total_payable_paise')::bigint as total_paise
from (
  select gen_random_uuid() as req, public.checkout_quote('gate-c-010-store', 'c0100000-0000-4000-8000-000000000008', gen_random_uuid()) as q
) s,
lateral (
  select public.payment_attempt_create((q->>'quote_id')::uuid, req, 'cashfree') as att
) a;

reset role;
select orders_private.payment_attempt_attach_provider(att_id, 'cf_recon_race_001', 'cf_sess_race_001', '{}'::jsonb) from _recon_init;
commit;
"@
Exec-Sql $setupRecon | Out-Null

$reconSql = @"
\set ON_ERROR_STOP on
begin;
select orders_private.reconcile_captured_payment('cashfree', 'cf_recon_race_001', 'cf_pay_race_999', 160000, 'upi', '{"vpa":"user@okaxis"}'::jsonb);
commit;
"@
Set-Content -Path "$ev/recon_thread.sql" -Value $reconSql
& docker --context desktop-linux cp "$ev/recon_thread.sql" "${c}:/tmp/recon_thread.sql"

$jobRecon1 = Start-ThreadJob {
  param($c, $Database)
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/recon_thread.sql 2>&1
  return [PSCustomObject]@{ Thread = 1; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

$jobRecon2 = Start-ThreadJob {
  param($c, $Database)
  $out = & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -v ON_ERROR_STOP=1 -f /tmp/recon_thread.sql 2>&1
  return [PSCustomObject]@{ Thread = 2; Output = ($out -join "`n"); ExitCode = $LASTEXITCODE }
} -ArgumentList $c, $Database

$rRecon1 = Receive-Job $jobRecon1 -Wait
$rRecon2 = Receive-Job $jobRecon2 -Wait

Write-Host "Recon Thread 1 ExitCode: $($rRecon1.ExitCode)"
Write-Host "Recon Thread 2 ExitCode: $($rRecon2.ExitCode)"

$combinedOutput = "$($rRecon1.Output)`n$($rRecon2.Output)"
if ($combinedOutput -notmatch 'ORDER_CREATED') { throw "ORDER_CREATED not found in outputs!" }
if ($combinedOutput -notmatch 'ALREADY_ORDER_CREATED') { throw "ALREADY_ORDER_CREATED idempotent replay not found in outputs!" }

$orderCount = (Exec-Sql "select count(*) from public.orders where store_id = 'gate-c-010-store';").Trim()
$stockRemaining = (Exec-Sql "select stock_quantity from public.product_offers where id = 'gate-c-010-offer';").Trim()

if ($orderCount -ne '1') { throw "Expected exactly 1 order row, found: $orderCount" }
if ($stockRemaining -ne '4') { throw "Expected stock decremented exactly once (5 - 1 = 4), found: $stockRemaining" }

Write-Host "PASS: Duplicate concurrent reconciliation race handled safely with zero duplicate orders and exact single stock decrement."

# -----------------------------------------------------------------------------
# Concurrency Test 4: Failed Transaction Rollback and Clean Lock Release
# -----------------------------------------------------------------------------
Write-Host "`n--- Concurrency Test 4: Failed Transaction Rollback & Immediate Lock Release ---"
$failRollbackSql = @"
\set ON_ERROR_STOP off
begin;
select * from public.product_offers where id = 'gate-c-010-offer' for update;
select 1 / 0;
rollback;
"@
Set-Content -Path "$ev/fail_rollback.sql" -Value $failRollbackSql
& docker --context desktop-linux cp "$ev/fail_rollback.sql" "${c}:/tmp/fail_rollback.sql"
& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -f /tmp/fail_rollback.sql *> $null

$probeSql = @"
begin;
select id, stock_quantity from public.product_offers where id = 'gate-c-010-offer' for update nowait;
commit;
"@
$probeResult = Exec-Sql $probeSql
if ($probeResult -notmatch 'gate-c-010-offer') {
  throw "Failed to immediately acquire lock post-rollback: $probeResult"
}
Write-Host "PASS: Failed transaction safely released locks without lingering holds."

Write-Host "`n=========================================================="
Write-Host "ALL CONCURRENCY SCENARIOS VERIFIED SUCCESSFULLY!"
Write-Host "=========================================================="
