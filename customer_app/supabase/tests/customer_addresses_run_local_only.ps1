param([string]$ContainerName = ('myoon-address-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$addressRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$addressEvidence = Join-Path $addressRoot 'artifacts/address_backend'
New-Item -ItemType Directory -Force $addressEvidence | Out-Null
if ($ContainerName -notmatch '^myoon-address-local-[a-z0-9-]+$') { throw 'Only a dedicated local address container is allowed' }
function Invoke-AddressDocker([string[]]$DockerArgs,[string]$LogName) {
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $addressEvidence $LogName)
  if ($LASTEXITCODE -ne 0) { throw "Local Docker check failed; see $LogName" }
}
function Invoke-AddressSqlFile([string]$File,[string]$LogName) {
  $addressLeaf = Split-Path -Leaf $File
  Invoke-AddressDocker @('cp',$File,"${ContainerName}:/tmp/$addressLeaf") 'sql_copy.log'
  $addressPsqlArgs=@('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1')
  # Versioned Cart008 and Address009 run as atomic migrations.
  if ($addressLeaf -like '*_cart.sql' -or $addressLeaf -like '*_customer_addresses.sql') { $addressPsqlArgs += '-1' }
  $addressPsqlArgs += @('-f',"/tmp/$addressLeaf")
  Invoke-AddressDocker $addressPsqlArgs $LogName
}
function Invoke-AddressScalar([string]$Sql) {
  $addressResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  if ($LASTEXITCODE -ne 0) { throw "Local scalar query failed: $addressResult" }
  return ($addressResult -join "`n").Trim()
}
function Assert-Address([bool]$Ok,[string]$Label) {
  if (-not $Ok) { throw "FAIL: $Label" }
  "PASS: $Label" | Tee-Object -FilePath (Join-Path $addressEvidence 'sql_concurrency.log') -Append
}
function Invoke-AddressRace([string]$Label,[string]$User,[string]$First,[string]$Second,[int]$SecondExit=3,[string]$SecondUser='') {
  $addressPaths = @()
  foreach ($addressActor in @('first','second')) {
    $addressCommand = if ($addressActor -eq 'first') { $First } else { $Second }
    $addressUser = if ($addressActor -eq 'second' -and $SecondUser) { $SecondUser } else { $User }
    $addressSleep = if ($addressActor -eq 'first') { 'select pg_sleep(2);' } else { '' }
    $addressText = @"
\set ON_ERROR_STOP on
begin;
\o /dev/null
set application_name='address-race-$addressActor';
set local role authenticated;
select set_config('request.jwt.claim.sub','$addressUser',true);
$addressCommand
$addressSleep
commit;
"@
    $addressPath = Join-Path $addressEvidence "sql_race_${Label}_${addressActor}.sql"
    [IO.File]::WriteAllText($addressPath,$addressText,[Text.UTF8Encoding]::new($false))
    Invoke-AddressDocker @('cp',$addressPath,"${ContainerName}:/tmp/race-$addressActor.sql") 'sql_copy.log'
    $addressPaths += $addressPath
  }
  $addressFirstOut=Join-Path $addressEvidence "sql_race_${Label}_first.out"
  $addressFirstErr=Join-Path $addressEvidence "sql_race_${Label}_first.err"
  $addressFirstProcess=Start-Process -FilePath docker -ArgumentList @('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-f','/tmp/race-first.sql') -PassThru -WindowStyle Hidden -RedirectStandardOutput $addressFirstOut -RedirectStandardError $addressFirstErr
  $addressLocked=$false
  for ($addressAttempt=0;$addressAttempt -lt 40;$addressAttempt++) {
    if ((Invoke-AddressScalar "select count(*) from pg_stat_activity where application_name='address-race-first' and wait_event='PgSleep'") -eq '1') { $addressLocked=$true; break }
    Start-Sleep -Milliseconds 100
  }
  Assert-Address $addressLocked "$Label first transaction reached locked overlap"
  $addressSecondProcess=Start-Process -FilePath docker -ArgumentList @('exec',$ContainerName,'psql','-U','postgres','-d','postgres','-v','ON_ERROR_STOP=1','-f','/tmp/race-second.sql') -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $addressEvidence "sql_race_${Label}_second.out") -RedirectStandardError (Join-Path $addressEvidence "sql_race_${Label}_second.err")
  $addressFirstProcess.WaitForExit(); $addressSecondProcess.WaitForExit()
  Assert-Address ($addressFirstProcess.ExitCode -eq 0) "$Label first independent PostgreSQL session succeeded"
  Assert-Address ($addressSecondProcess.ExitCode -eq $SecondExit) "$Label concurrent session result enforced"
}

Invoke-AddressDocker @('run','-d','--name',$ContainerName,'-e','POSTGRES_PASSWORD=local-address-only','public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'
$addressReady=$false
for ($addressAttempt=0;$addressAttempt -lt 60;$addressAttempt++) {
  # The image uses a socket-only temporary server during initialization.
  # TCP readiness waits for the final server after its planned restart.
  & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
  if ($LASTEXITCODE -eq 0) { $addressReady=$true; break }
  Start-Sleep -Milliseconds 500
}
if (-not $addressReady) { throw 'Disposable local PostgreSQL did not become ready' }
Invoke-AddressScalar 'select version()' | Out-File (Join-Path $addressEvidence 'sql_version.log')
$addressMigrations=@(Get-ChildItem (Join-Path $addressRoot 'supabase/migrations/*.sql') | Sort-Object Name)
# Existing versioned 001-006 plus Cart008, unchanged. No007.
if ($addressMigrations.Count -ne 8) { throw 'Reinspect migration history before loading anything beyond 001-006,008,009' }
foreach ($addressMigration in $addressMigrations) { Invoke-AddressSqlFile $addressMigration.FullName "sql_base_$($addressMigration.BaseName).log" }
if ((Get-FileHash (Join-Path $addressRoot 'supabase/proposals/009_customer_addresses.sql')).Hash -ne (Get-FileHash (Join-Path $addressRoot 'supabase/migrations/20261107135333_customer_addresses.sql')).Hash) { throw 'Proposal/versioned SQL mismatch' }
Invoke-AddressSqlFile (Join-Path $PSScriptRoot 'customer_addresses_local_only.sql') 'sql_tests.log'
Invoke-AddressSqlFile (Join-Path $PSScriptRoot 'customer_addresses_rollback_local_only.sql') 'sql_rollback.log'
Invoke-AddressSqlFile (Join-Path $PSScriptRoot 'customer_addresses_local_only.sql') 'sql_recovery_tests.log'
Invoke-AddressSqlFile (Join-Path $PSScriptRoot 'customer_addresses_concurrency_setup_local_only.sql') 'sql_concurrency_setup.log'
[IO.File]::WriteAllText((Join-Path $addressEvidence 'sql_concurrency.log'),'')
$addressPayload='public.address_local_test_payload()'
Invoke-AddressRace 'first_creates' '00000000-0000-0000-0000-00000000adc1' "select public.address_save($addressPayload,'10000000-0000-0000-0000-000000000001',true);" "select public.address_save($addressPayload,'10000000-0000-0000-0000-000000000002',true);" 0
Assert-Address ((Invoke-AddressScalar "select count(*)||':'||count(*) filter(where is_default) from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc1'") -eq '2:1') 'concurrent first creates produce two rows and one default'
$addressRetry="select public.address_save($addressPayload,'20000000-0000-0000-0000-000000000001',true);"
Invoke-AddressRace 'create_retry' '00000000-0000-0000-0000-00000000adc2' $addressRetry $addressRetry 0
Assert-Address ((Invoke-AddressScalar "select count(*) from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc2'") -eq '1') 'concurrent create replay persists once'
Invoke-AddressRace 'default_switches' '00000000-0000-0000-0000-00000000adc3' "select public.address_set_default('30000000-0000-0000-0000-000000000002');" "select public.address_set_default('30000000-0000-0000-0000-000000000001');" 0
Assert-Address ((Invoke-AddressScalar "select count(*) from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc3' and is_default") -eq '1') 'concurrent switches retain exactly one default'
Assert-Address ((Invoke-AddressScalar "select id from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc3' and is_default") -eq '30000000-0000-0000-0000-000000000001') 'serialized later switch wins'
Invoke-AddressRace 'delete_edit' '00000000-0000-0000-0000-00000000adc4' "select public.address_delete('40000000-0000-0000-0000-000000000001');" "select public.address_save($addressPayload,'40000000-0000-0000-0000-000000000001',false);" 3
Assert-Address ((Invoke-AddressScalar "select count(*) from public.customer_addresses where id='40000000-0000-0000-0000-000000000001'") -eq '0') 'concurrent stale edit never resurrects deleted address'
Assert-Address ((Invoke-AddressScalar "select id from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc4' and is_default") -eq '40000000-0000-0000-0000-000000000002') 'concurrent delete promotes surviving default'
Invoke-AddressRace 'cross_owner_uuid' '00000000-0000-0000-0000-00000000adc5' "select public.address_save($addressPayload,'50000000-0000-0000-0000-000000000001',true);" "select public.address_save($addressPayload || jsonb_build_object('line1','OTHER LOCAL ADDRESS'),'50000000-0000-0000-0000-000000000001',true);" 3 '00000000-0000-0000-0000-00000000adc1'
Assert-Address ((Invoke-AddressScalar "select user_id from public.customer_addresses where id='50000000-0000-0000-0000-000000000001'") -eq '00000000-0000-0000-0000-00000000adc5') 'cross-owner UUID collision never transfers ownership'
Assert-Address ((Invoke-AddressScalar "select line1 from public.customer_addresses where id='50000000-0000-0000-0000-000000000001'") -eq 'LOCAL TEST ADDRESS') 'cross-owner UUID collision never overwrites address'
# Independent backend connection verifies durable state after completed sessions.
$addressContract=Invoke-AddressScalar "set role authenticated; set request.jwt.claim.sub='00000000-0000-0000-0000-00000000adc2'; select public.address_list();"
$addressJson=($addressContract -split "`n" | Where-Object { $_.StartsWith('{') }) -join "`n"
$null=ConvertFrom-Json $addressJson
[IO.File]::WriteAllText((Join-Path $addressEvidence 'sql_address_list_contract.json'),$addressJson,[Text.UTF8Encoding]::new($false))
Assert-Address (($addressJson | ConvertFrom-Json).addresses.Count -eq 1) 'fresh connection reads persisted address snapshot'
Invoke-AddressDocker @('restart',$ContainerName) 'sql_restart.log'
for ($addressAttempt=0;$addressAttempt -lt 60;$addressAttempt++) {
  & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
  if ($LASTEXITCODE -eq 0) { break }; Start-Sleep -Milliseconds 500
}
Assert-Address ((Invoke-AddressScalar "select count(*) from public.customer_addresses where user_id='00000000-0000-0000-0000-00000000adc2'") -eq '1') 'database restart retains committed addresses'
$addressCounts=@('sql_tests.log','sql_recovery_tests.log','sql_rollback.log','sql_concurrency.log') | ForEach-Object {
  $_ + ': ' + (Select-String -Path (Join-Path $addressEvidence $_) -Pattern 'PASS:').Count
}
$addressCounts | Set-Content (Join-Path $addressEvidence 'sql_counts.log')
Invoke-AddressDocker @('stop',$ContainerName) 'sql_container_stop.log'
$addressCounts

