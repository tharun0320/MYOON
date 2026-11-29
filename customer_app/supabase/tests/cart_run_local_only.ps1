param([string]$ContainerName = ('myoon-cart-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$cartRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$cartEvidence = Join-Path $cartRoot 'artifacts/cart_backend'
New-Item -ItemType Directory -Force $cartEvidence | Out-Null
if ($ContainerName -notmatch '^myoon-cart-local-[a-z0-9-]+$') { throw 'Only a dedicated local cart container is allowed' }
function Invoke-CartDocker([string[]]$DockerArgs,[string]$LogName) {
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $cartEvidence $LogName)
  if ($LASTEXITCODE -ne 0) { throw "Local Docker check failed; see $LogName" }
}
function Invoke-CartSqlFile([string]$File,[string]$LogName) {
  $cartLeaf = Split-Path -Leaf $File
  Invoke-CartDocker @('cp',$File,"${ContainerName}:/tmp/$cartLeaf") 'sql_copy.log'
  $cartPsqlArgs=@('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1')
  # Cart migration 008 (now versioned in supabase/migrations) runs as one transaction.
  if ($cartLeaf -like '*_cart.sql') { $cartPsqlArgs += '-1' }
  $cartPsqlArgs += @('-f',"/tmp/$cartLeaf")
  Invoke-CartDocker $cartPsqlArgs $LogName
}
function Invoke-CartScalar([string]$Sql) {
  $cartResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  if ($LASTEXITCODE -ne 0) { throw "Local scalar query failed: $cartResult" }
  return ($cartResult -join "`n").Trim()
}
function Assert-Cart([bool]$Ok,[string]$Label) {
  if (-not $Ok) { throw "FAIL: $Label" }
  "PASS: $Label" | Tee-Object -FilePath (Join-Path $cartEvidence 'sql_concurrency.log') -Append
}
function Invoke-CartRace([string]$Label,[string]$User,[string]$First,[string]$Second,[int]$SecondExit=3) {
  $cartPaths = @()
  foreach ($cartActor in @('first','second')) {
    $cartCommand = if ($cartActor -eq 'first') { $First } else { $Second }
    $cartSleep = if ($cartActor -eq 'first') { 'select pg_sleep(2);' } else { '' }
    $cartText = @"
\set ON_ERROR_STOP on
begin;
set application_name='cart-race-$cartActor';
set local role authenticated;
select set_config('request.jwt.claim.sub','$User',true);
$cartCommand
$cartSleep
commit;
"@
    $cartPath = Join-Path $cartEvidence "sql_race_${Label}_${cartActor}.sql"
    [IO.File]::WriteAllText($cartPath,$cartText,[Text.UTF8Encoding]::new($false))
    Invoke-CartDocker @('cp',$cartPath,"${ContainerName}:/tmp/race-$cartActor.sql") 'sql_copy.log'
    $cartPaths += $cartPath
  }
  $cartFirstOut=Join-Path $cartEvidence "sql_race_${Label}_first.out"
  $cartFirstErr=Join-Path $cartEvidence "sql_race_${Label}_first.err"
  $cartFirstProcess=Start-Process -FilePath docker -ArgumentList @('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-f','/tmp/race-first.sql') -PassThru -WindowStyle Hidden -RedirectStandardOutput $cartFirstOut -RedirectStandardError $cartFirstErr
  $cartLocked=$false
  for ($cartAttempt=0;$cartAttempt -lt 40;$cartAttempt++) {
    if ((Invoke-CartScalar "select count(*) from pg_stat_activity where application_name='cart-race-first' and wait_event='PgSleep'") -eq '1') { $cartLocked=$true; break }
    Start-Sleep -Milliseconds 100
  }
  Assert-Cart $cartLocked "$Label first transaction reached locked overlap"
  $cartSecondProcess=Start-Process -FilePath docker -ArgumentList @('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-f','/tmp/race-second.sql') -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $cartEvidence "sql_race_${Label}_second.out") -RedirectStandardError (Join-Path $cartEvidence "sql_race_${Label}_second.err")
  $cartFirstProcess.WaitForExit(); $cartSecondProcess.WaitForExit()
  Assert-Cart ($cartFirstProcess.ExitCode -eq 0) "$Label first independent PostgreSQL session succeeded"
  Assert-Cart ($cartSecondProcess.ExitCode -eq $SecondExit) "$Label concurrent session result enforced"
}

Invoke-CartDocker @('run','-d','--name',$ContainerName,'-e','POSTGRES_PASSWORD=local-cart-only','public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'
$cartReady=$false
for ($cartAttempt=0;$cartAttempt -lt 60;$cartAttempt++) {
  # The image uses a socket-only temporary server during initialization.
  # TCP readiness waits for the final server after its planned restart.
  & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
  if ($LASTEXITCODE -eq 0) { $cartReady=$true; break }
  Start-Sleep -Milliseconds 500
}
if (-not $cartReady) { throw 'Disposable local PostgreSQL did not become ready' }
Invoke-CartScalar 'select version()' | Out-File (Join-Path $cartEvidence 'sql_version.log')
$cartMigrations=@(Get-ChildItem (Join-Path $cartRoot 'supabase/migrations/*.sql') | Sort-Object Name)
# 001-006 plus cart 008 (applied hosted as 20261107071409_cart, 7 Nov 2026).
if ($cartMigrations.Count -ne 7) { throw 'Reinspect migration history before loading anything beyond 001-006 and 008' }
foreach ($cartMigration in $cartMigrations) { Invoke-CartSqlFile $cartMigration.FullName "sql_base_$($cartMigration.BaseName).log" }
Invoke-CartSqlFile (Join-Path $PSScriptRoot 'cart_local_only.sql') 'sql_tests.log'
Invoke-CartSqlFile (Join-Path $PSScriptRoot 'cart_rollback_local_only.sql') 'sql_rollback.log'
# Replay complete behavior after rollback recovery, not just object existence.
Invoke-CartSqlFile (Join-Path $PSScriptRoot 'cart_local_only.sql') 'sql_recovery_tests.log'
Invoke-CartSqlFile (Join-Path $PSScriptRoot 'cart_concurrency_setup_local_only.sql') 'sql_concurrency_setup.log'
[IO.File]::WriteAllText((Join-Path $cartEvidence 'sql_concurrency.log'),'')
Invoke-CartRace 'fifty' '00000000-0000-0000-0000-00000000ccc1' "select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-50','cart-race-variant-50',1);" "select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-51','cart-race-variant-51',1);"
Assert-Cart ((Invoke-CartScalar "select count(*) from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc1'") -eq '50') 'concurrent distinct additions respect total fifty across stores'
Invoke-CartRace 'ten' '00000000-0000-0000-0000-00000000ccc2' "select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-1','cart-race-variant-1',1);" "select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-1','cart-race-variant-1',1);"
Assert-Cart ((Invoke-CartScalar "select quantity from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc2'") -eq '10') 'concurrent same line additions respect ten without lost update'
$cartRetry="select public.cart_mutate('add','30000000-0000-0000-0000-000000000001','cart-race-offer-1','cart-race-variant-1',1);"
Invoke-CartRace 'retry' '00000000-0000-0000-0000-00000000ccc3' $cartRetry $cartRetry 0
Assert-Cart ((Invoke-CartScalar "select quantity from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc3'") -eq '1') 'concurrent identical request executes once'
Invoke-CartRace 'restore' '00000000-0000-0000-0000-00000000ccc3' "select public.cart_mutate('add',gen_random_uuid(),'cart-race-offer-1','cart-race-variant-1',2);" "select public.cart_mutate('restore',gen_random_uuid(),'cart-race-offer-1','cart-race-variant-1',1);" 0
Assert-Cart ((Invoke-CartScalar "select quantity from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc3'") -eq '3') 'Undo after concurrent device re-add preserves current server quantity'
$cartMergeFirst='select public.cart_merge_guest(''40000000-0000-0000-0000-000000000001'',''[{"offer_id":"cart-race-offer-49","variant_id":"cart-race-variant-49","quantity":1},{"offer_id":"cart-race-offer-50","variant_id":"cart-race-variant-50","quantity":1}]'');'
$cartMergeSecond='select public.cart_merge_guest(''40000000-0000-0000-0000-000000000002'',''[{"offer_id":"cart-race-offer-51","variant_id":"cart-race-variant-51","quantity":1},{"offer_id":"cart-race-offer-52","variant_id":"cart-race-variant-52","quantity":1}]'');'
Invoke-CartRace 'merge' '00000000-0000-0000-0000-00000000ccc4' $cartMergeFirst $cartMergeSecond
Assert-Cart ((Invoke-CartScalar "select count(*) from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc4'") -eq '50') 'concurrent merge obeys total line limit'
Assert-Cart ((Invoke-CartScalar "select count(*) from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ccc4' and offer_id in ('cart-race-offer-51','cart-race-offer-52')") -eq '0') 'losing guest merge has no partial lines'
Assert-Cart ((Invoke-CartScalar "select count(*) from cart_private.requests where user_id='00000000-0000-0000-0000-00000000ccc4' and request_id='40000000-0000-0000-0000-000000000002'") -eq '0') 'failed merge request marker rolled back for safe recovery'
$cartBehaviorCount=(Select-String -Path (Join-Path $cartEvidence 'sql_tests.log') -Pattern 'PASS:').Count
$cartRaceCount=(Select-String -Path (Join-Path $cartEvidence 'sql_concurrency.log') -Pattern 'PASS:').Count
$cartContract=Invoke-CartScalar "set role authenticated; set request.jwt.claim.sub='00000000-0000-0000-0000-00000000ccc3'; select public.cart_get();"
# psql emits command tags for SET; retain only the actual single JSON result.
$cartContractJson=($cartContract -split "`n" | Where-Object { $_.StartsWith('{') }) -join "`n"
$null=ConvertFrom-Json $cartContractJson
[IO.File]::WriteAllText((Join-Path $cartEvidence 'cart_get_local_contract.json'),$cartContractJson,[Text.UTF8Encoding]::new($false))
"Local PostgreSQL behavior: $cartBehaviorCount assertions; concurrency: $cartRaceCount assertions. Container: $ContainerName. No hosted access."
# Leave this isolated container stopped for reproducible forensic inspection.
Invoke-CartDocker @('stop',$ContainerName) 'sql_container_stop.log'
