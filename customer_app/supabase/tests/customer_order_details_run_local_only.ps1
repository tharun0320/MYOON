# LOCAL ONLY runner for Proposal 023 (customer_order_details).
# Disposable container: no network, no published ports, no host mounts.
# Never connects to hosted Supabase.
param([string]$ContainerName = ('myoon-cod023-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$evidence = Join-Path $root 'artifacts/stage2b_orders/sql'
New-Item -ItemType Directory -Force $evidence | Out-Null
$image = 'public.ecr.aws/supabase/postgres:17.11.0.006'

if ($ContainerName -notmatch '^myoon-cod023-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local 023 container is allowed'
}

# 0. Approved artifacts must be byte-identical (never modified by 023).
$expected = @{
  'supabase/deployments/orders_stage3_v1/orders_stage3_v1.sql' = '82c6387ca6499e54037c07cd5cb6902d4631baeb9f893da3bcef93bc2ce70968'
  'supabase/deployments/orders_stage3_v1/orders_stage3_v1_emergency_rollback.sql' = '7ff52256cc58269aae888de3db2517e87fe46fbff9f692b6bce86b0bb01e5996'
  'supabase/deployments/orders_stage3_v1/manifest.json' = '31de9af0422af90823f39d491c45e1d3a67a4be4f55e23958d7d9a3ab8ce782f'
}
foreach ($k in $expected.Keys) {
  $h = (Get-FileHash -Algorithm SHA256 (Join-Path $root $k)).Hash.ToLower()
  if ($h -ne $expected[$k]) { throw "Approved artifact changed: $k ($h)" }
}
$proposalPrefixes = @{
  '011_orders_foundation.sql' = 'c83acba2'; '011_atomic_order_creation.sql' = 'afee4aea'
  '012_order_history_and_details.sql' = '8a93766e'; '013_order_cancellation.sql' = '21c69659'
  '014_seller_fulfillment.sql' = 'c28db88f'; '015_dispatch_foundation.sql' = '15665d03'
  '016_rider_acceptance.sql' = '232c8f99'; '017_dispatch_fallback_and_notifications.sql' = '356e7080'
  '018_verified_boutique_handover.sql' = 'ac4f094d'; '019_verified_delivery_cod.sql' = '8533edc2'
  '020_orders_security_reliability.sql' = '8ea98e57'
}
foreach ($k in $proposalPrefixes.Keys) {
  $h = (Get-FileHash -Algorithm SHA256 (Join-Path $root "supabase/proposals/$k")).Hash.ToLower()
  if (-not $h.StartsWith($proposalPrefixes[$k])) { throw "Approved proposal changed: $k" }
}
'PASS: bundle, rollback, manifest and Proposals 011-020 hashes unchanged' | Tee-Object (Join-Path $evidence 'hashes.log')

function Invoke-Docker([string[]]$DockerArgs, [string]$LogName) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $evidence $LogName)
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  if ($code -ne 0) { throw "Local Docker command failed; see $LogName" }
}
function Invoke-SqlFile([string]$File, [string]$LogName) {
  $leaf = Split-Path -Leaf $File
  Invoke-Docker @('cp', $File, "${ContainerName}:/tmp/$leaf") 'copy.log'
  Invoke-Docker @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1', '-f', "/tmp/$leaf") $LogName
}
function Invoke-Scalar([string]$Sql) {
  $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  $r = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $code = $LASTEXITCODE; $ErrorActionPreference = $prev
  if ($code -ne 0) { throw "Local scalar query failed: $r" }
  return ($r -join "`n").Trim()
}
# Fingerprint of every pre-existing function definition + ACL in public/orders_private.
$fingerprintSql = @"
select count(*) || ':' || md5(string_agg(p.oid::regprocedure::text || pg_get_functiondef(p.oid) || coalesce(p.proacl::text, ''), '|' order by p.oid::regprocedure::text))
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname in ('public', 'orders_private') and p.prokind = 'f'
  and p.proname not in ('customer_order_details', 'customer_order_details_owned')
"@
$newCountSql = "select count(*) from pg_proc where proname in ('customer_order_details','customer_order_details_owned')"

$passTotal = 0
function Invoke-Suite([string]$LogName) {
  Invoke-SqlFile (Join-Path $root 'supabase/tests/customer_order_details_local_only.sql') $LogName
  $log = Get-Content (Join-Path $evidence $LogName) -Raw
  if ($log -match 'FAIL:') { throw "Suite failed; see $LogName" }
  $count = ([regex]::Matches($log, 'NOTICE:\s+PASS:')).Count
  if ($count -ne 21) { throw "Expected 21 PASS assertions, saw $count; see $LogName" }
  return $count
}

Write-Host "Starting disposable container $ContainerName (no network)..."
Invoke-Docker @('run', '-d', '--network', 'none', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-023-only', $image) 'container.log'
try {
  $info = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($info.Config.Image -ne $image -or $info.HostConfig.NetworkMode -ne 'none' -or
      $info.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($info.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected isolated local container'
  }
  $ready = $false
  for ($i = 0; $i -lt 120; $i++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $ready = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $ready) { throw 'Local PostgreSQL did not become ready' }
  Start-Sleep -Seconds 3
  Invoke-Scalar 'select version()' | Out-File (Join-Path $evidence 'version.log')

  foreach ($m in (Get-ChildItem (Join-Path $root 'supabase/migrations/*.sql') | Sort-Object Name)) {
    Invoke-SqlFile $m.FullName "base_$($m.BaseName).log"
  }
  Invoke-SqlFile (Join-Path $root 'supabase/deployments/orders_stage3_v1/orders_stage3_v1.sql') 'bundle_011_020.log'

  $f0 = Invoke-Scalar $fingerprintSql
  "baseline+bundle fingerprint: $f0" | Tee-Object (Join-Path $evidence 'fingerprint.log')

  # Apply 023 twice: re-runnable, and existing functions must be untouched.
  Invoke-SqlFile (Join-Path $root 'supabase/proposals/023_customer_order_details.sql') 'apply_023_first.log'
  Invoke-SqlFile (Join-Path $root 'supabase/proposals/023_customer_order_details.sql') 'apply_023_second.log'
  $f1 = Invoke-Scalar $fingerprintSql
  if ($f1 -ne $f0) { throw "023 changed an existing function: $f0 -> $f1" }
  if ((Invoke-Scalar $newCountSql) -ne '2') { throw '023 should add exactly two functions' }
  'PASS: 023 applied twice; 0 existing functions/grants changed; exactly 2 functions added' | Tee-Object -Append (Join-Path $evidence 'fingerprint.log')

  $passTotal += Invoke-Suite 'suite_after_apply.log'

  # Rollback restores the exact pre-023 state; re-apply works again.
  Invoke-Scalar 'drop function if exists public.customer_order_details(uuid); drop function if exists orders_private.customer_order_details_owned(uuid);' | Out-Null
  $f2 = Invoke-Scalar $fingerprintSql
  if ($f2 -ne $f0 -or (Invoke-Scalar $newCountSql) -ne '0') { throw 'Rollback did not restore the pre-023 state' }
  $odAfterRollback = Invoke-Scalar "select has_function_privilege('authenticated','public.order_details(uuid)','execute')"
  if ($odAfterRollback -ne 't') { throw 'order_details must remain available after rollback' }
  'PASS: rollback restores pre-023 fingerprint; order_details still executable' | Tee-Object -Append (Join-Path $evidence 'fingerprint.log')

  Invoke-SqlFile (Join-Path $root 'supabase/proposals/023_customer_order_details.sql') 'apply_023_reapply.log'
  $passTotal += Invoke-Suite 'suite_after_reapply.log'

  "RESULT: PASS — $passTotal suite assertions + 4 structural checks (hashes, fingerprint/idempotency, rollback, re-apply)" | Tee-Object (Join-Path $evidence 'result.log')
}
finally {
  & docker rm -f $ContainerName *> $null
}
