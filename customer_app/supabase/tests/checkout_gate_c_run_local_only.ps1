param([string]$ContainerName = ('myoon-gate-c-local-' + (Get-Date -Format 'yyyyMMddHHmmss')),
      [switch]$ResumeApprovedEmptyContainer)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$quoteRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$quoteEvidence = Join-Path $quoteRoot ('artifacts/gate_c_local/' + $ContainerName)
if((Test-Path -LiteralPath $quoteEvidence) -and -not $ResumeApprovedEmptyContainer){throw 'Refuse to overwrite existing Gate C evidence'}
New-Item -ItemType Directory -Force $quoteEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-gate-c-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local quote container is allowed'
}

# Owner-approved LOCAL ONLY. Existing databases and containers are never mutated.
$script:GateDocker='C:/Program Files/Docker/Docker/resources/bin/docker.exe'
if(@(Get-ChildItem Env: | Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker/Compose overrides are prohibited'}
if((& $script:GateDocker context show).Trim() -ne 'desktop-linux'){throw 'Unexpected Docker context'}
if((& $script:GateDocker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Nonlocal Docker endpoint'}
function docker { & $script:GateDocker --context desktop-linux @args }
$gateImage='sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2'
$foundImage=(docker image inspect public.ecr.aws/supabase/postgres:17.11.0.006 | ConvertFrom-Json)[0]
if($foundImage.Id -ne $gateImage){throw 'Pinned cached image mismatch'}
if($ResumeApprovedEmptyContainer){
  $resumeInfo=(docker inspect $ContainerName|ConvertFrom-Json)[0]
  $createdId=(Get-Content (Join-Path $quoteEvidence 'sql_container.log') -Raw).Trim()
  if($resumeInfo.Id -ne $createdId -or $resumeInfo.Config.Labels.'myoon.gate-c' -ne 'synthetic-local-only'){
    throw 'Only the newly created, recorded Gate C container may resume'
  }
  $gateOriginalState=@(Get-Content (Join-Path $quoteEvidence 'existing_containers_before.json') -Raw|ConvertFrom-Json)
  $gateOriginalIds=@($gateOriginalState.Id)
  $gateOriginalVolumes=@(Get-Content (Join-Path $quoteEvidence 'existing_volumes_before.json') -Raw|ConvertFrom-Json)
}else{
$gateOriginalIds=@(docker ps -aq | Sort-Object)
$gateOriginalVolumes=@(docker volume ls -q | Sort-Object)
$gateOriginalState=@(foreach($id in $gateOriginalIds){$x=(docker inspect $id|ConvertFrom-Json)[0];[pscustomobject]@{Id=$x.Id;Name=$x.Name;Status=$x.State.Status;StartedAt=$x.State.StartedAt;FinishedAt=$x.State.FinishedAt;Restarts=$x.RestartCount;Mounts=$x.Mounts;Image=$x.Image}})
$gateOriginalState|ConvertTo-Json -Depth 12|Set-Content (Join-Path $quoteEvidence 'existing_containers_before.json')
$gateOriginalVolumes|ConvertTo-Json|Set-Content (Join-Path $quoteEvidence 'existing_volumes_before.json')
if(@(docker ps -a --format '{{.Names}}' | Where-Object {$_ -eq $ContainerName}).Count){throw 'Container name already exists; refuse reuse'}
}
$gateBaselineSql="select jsonb_build_object('table_exists',to_regclass('myoon_local_smoke.persistence_probe') is not null,'rows',(select jsonb_agg(to_jsonb(t) order by id) from myoon_local_smoke.persistence_probe t))::text;"
if($ResumeApprovedEmptyContainer){
  $gateLocalBefore=(Get-Content (Join-Path $quoteEvidence 'persistent_dummy_before.json') -Raw).Trim()
}else{
$gateLocalBefore=(docker exec myoon-local-postgres psql -h /var/run/postgresql -U supabase_admin -d postgres -At -v ON_ERROR_STOP=1 -c $gateBaselineSql) -join "`n"
if($LASTEXITCODE -ne 0){throw 'Persistent harmless baseline read failed'}
$gateLocalBefore|Set-Content (Join-Path $quoteEvidence 'persistent_dummy_before.json')
}

function Invoke-QuoteDocker([string[]]$DockerArgs, [string]$LogName) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & docker @DockerArgs 2>&1 | Out-File -Encoding utf8 (Join-Path $quoteEvidence $LogName)
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local Docker command failed; see $LogName" }
}

function Invoke-QuoteSqlFile([string]$File, [string]$LogName) {
  $quoteLeaf = Split-Path -Leaf $File
  Invoke-QuoteDocker @('cp', $File, "${ContainerName}:/tmp/$quoteLeaf") 'sql_copy.log'
  $quotePsqlArgs = @('exec', $ContainerName, 'psql', '-h', '/var/run/postgresql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($quoteLeaf -match '^\d{14}_.*\.sql$') {
    $quotePsqlArgs += '-1'
  }
  $quotePsqlArgs += @('-f', "/tmp/$quoteLeaf")
  Invoke-QuoteDocker $quotePsqlArgs $LogName
}

function Invoke-QuoteScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $quoteResult = & docker exec $ContainerName psql -h /var/run/postgresql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
  $exitCode = $LASTEXITCODE
  $ErrorActionPreference = $prevEap
  if ($exitCode -ne 0) { throw "Local scalar query failed: $quoteResult" }
  return ($quoteResult -join "`n").Trim()
}

function Assert-Quote([bool]$Ok, [string]$Label) {
  if (-not $Ok) { throw "FAIL: $Label" }
  "PASS: $Label" | Tee-Object -FilePath (Join-Path $quoteEvidence 'sql_concurrency.log') -Append
}

Write-Host "Starting disposable PostgreSQL 17 container: $ContainerName..."
if(-not $ResumeApprovedEmptyContainer){
$gateOldPassword=$env:POSTGRES_PASSWORD
try {
  $env:POSTGRES_PASSWORD=[Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
  Invoke-QuoteDocker @('run','-d','--pull=never','--name',$ContainerName,'--label','myoon.gate-c=synthetic-local-only','--network','none','--tmpfs','/var/lib/postgresql/data:rw,nosuid,nodev,size=512m','--health-cmd','pg_isready -h /var/run/postgresql -U postgres -d postgres','--health-interval','5s','--health-timeout','3s','--health-retries','6','-e','POSTGRES_PASSWORD',$gateImage,'postgres','-D','/etc/postgresql','-c','listen_addresses=','-c','unix_socket_directories=/var/run/postgresql') 'sql_container.log'
} finally { $env:POSTGRES_PASSWORD=$gateOldPassword; $gateOldPassword=$null }
}

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Image -ne $gateImage -or $containerInfo.HostConfig.NetworkMode -ne 'none' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -in @('bind','volume') }).Count -gt 0 -or
      $containerInfo.HostConfig.Tmpfs.'/var/lib/postgresql/data' -ne 'rw,nosuid,nodev,size=512m') {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $quoteReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h /var/run/postgresql -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $quoteReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $quoteReady) { throw 'Disposable local PostgreSQL did not become ready' }
  if((docker exec $ContainerName stat -f -c '%T' /var/lib/postgresql/data).Trim() -ne 'tmpfs'){
    throw 'Actual PGDATA filesystem is not tmpfs'
  }
  if((Invoke-QuoteScalar "select current_setting('data_directory')='/var/lib/postgresql/data' and current_setting('listen_addresses')=''") -ne 't'){
    throw 'Unexpected PGDATA or enabled TCP listeners'
  }

  Invoke-QuoteScalar 'select version()' | Out-File (Join-Path $quoteEvidence 'sql_version.log')

  # 1. Apply existing versioned migrations 001-006, 008, 009 (exactly 8 baseline migrations)
  $versionedMigrations = @(Get-ChildItem (Join-Path $quoteRoot 'supabase/migrations/*.sql') | Where-Object { $_.Name -notlike '*checkout_quotes.sql' } | Sort-Object Name)
  $expectedMigrations = @(
    '20261029172036_create_profiles.sql', '20261104060738_home_catalog.sql',
    '20261105085901_store_hours_exception_fix.sql', '20261105183422_search_catalog.sql',
    '20261106053715_search_stores.sql', '20261106175528_product_details.sql',
    '20261107071409_cart.sql', '20261107135333_customer_addresses.sql'
  )
  if (($versionedMigrations.Name -join ',') -cne ($expectedMigrations -join ',')) {
    throw 'Exact approved001-006008009 disposable baseline filenames required'
  }
  $gateInputs=@($versionedMigrations.FullName)+(Join-Path $quoteRoot 'supabase/migrations/20261109122703_checkout_quotes.sql')
  if((Get-FileHash $gateInputs[-1]).Hash -ne '1C70454E856BC80F03FF4A9C8667BBED8D208F764ED91BE75CD3C8E44C81F41D'){throw 'Approved 010 checksum mismatch'}
  $gateHashes=@(Get-FileHash $gateInputs | Select-Object Path,Hash)
  $gateHashes|ConvertTo-Json|Set-Content (Join-Path $quoteEvidence 'migration_manifest.json')
  $gateTables=Invoke-QuoteScalar "select count(*) from pg_tables where schemaname='public'"
  if($gateTables -ne '0'){throw 'New container is not an empty application database'}
  $gateIsolation=[pscustomobject]@{Container=$ContainerName;Image=$containerInfo.Image;Network=$containerInfo.HostConfig.NetworkMode;PublishedPorts=$containerInfo.HostConfig.PortBindings;Mounts=$containerInfo.Mounts;HostApplicationTablesBefore=$gateTables;SyntheticOnly=$true}
  $gateIsolation|ConvertTo-Json -Depth 10|Set-Content (Join-Path $quoteEvidence 'isolation_before_fixtures.json')
  foreach ($migration in $versionedMigrations) {
    Invoke-QuoteSqlFile $migration.FullName "sql_base_$($migration.BaseName).log"
  }

  # 2. Apply Timestamped Migration (Verified 010)
  Write-Host "Applying Timestamped Migration (010)..."
  Invoke-QuoteSqlFile (Join-Path $quoteRoot 'supabase/migrations/20261109122703_checkout_quotes.sql') 'sql_proposal.log'

  # 3. Run Behavior & Security Tests
  Write-Host "Running Proposal 010 SQL security suite..."
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'checkout_quotes_local_only.sql') 'sql_tests.log'

  # Existing008/009 behavior suites run unchanged with010 triggers installed.
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'cart_local_only.sql') 'sql_cart_regression.log'
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'customer_addresses_local_only.sql') 'sql_address_regression.log'

  # 4. Run Rollback Test
  Write-Host "Running Proposal 010 rollback test..."
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'checkout_quotes_rollback_local_only.sql') 'sql_rollback.log'

  # 5. Recovery Verification
  Write-Host "Running Proposal 010 recovery verification..."
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'checkout_quotes_local_only.sql') 'sql_recovery_tests.log'

  # 6. Concurrency & Row-Lock Serialization Test
  Write-Host "Testing concurrency & profile row lock serialization..."
  [IO.File]::WriteAllText((Join-Path $quoteEvidence 'sql_concurrency.log'), '')

  # Setup test data for concurrency
  $setupSql = @"
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000ad99', 'concurrency-user@local.invalid');
insert into public.profiles (id, display_name) values ('00000000-0000-0000-0000-00000000ad99', 'Concurrency Alice') on conflict (id) do update set display_name = excluded.display_name;
insert into public.stores (id, name, status, address, category_label) values ('store-concurrent', 'Concurrent Boutique', 'approved', 'Alwarpet', 'Womenswear');
insert into public.products (id, name, description) values ('prod-concurrent', 'Concurrent Silk', 'Saree');
insert into public.product_variants (id, product_id, color_name) values ('var-concurrent', 'prod-concurrent', 'Red');
insert into public.product_offers (id, product_id, store_id, price_paise, currency, in_stock, is_active) values ('offer-concurrent', 'prod-concurrent', 'store-concurrent', 250000, 'INR', true, true);
insert into public.offer_variant_stock (offer_id, product_id, variant_id, in_stock, stock_quantity, price_paise) values ('offer-concurrent', 'prod-concurrent', 'var-concurrent', true, 10, 250000);
insert into public.hsn_rate_rules (hsn_code, description, min_piece_price_paise, max_piece_price_paise, rate_basis_points, effective_from, verification_status, source_notification) values ('6204', 'Apparel', 0, 250000, 500, '2024-01-01', 'verified', 'Notification No. 01/2017-CT(R)') on conflict do nothing;
insert into public.product_tax_classifications (product_id, hsn_code, verification_status) values ('prod-concurrent', '6204', 'verified');
insert into public.store_tax_profiles (store_id, revision, is_current, legal_name, gstin, gst_registered, seller_state_code, taxpayer_type, tax_model, delivery_tax_rate_basis_points, verification_status) values ('store-concurrent', 1, true, 'Concurrent Boutique', '33AABCM1234F1Z4', true, '33', 'regular', 'inclusive', 1800, 'verified');
insert into public.store_delivery_policies (id, store_id, revision, is_current, status, coverage_mode, base_fee_paise, quote_validity_seconds) values ('10000000-0000-0000-0000-000000000099', 'store-concurrent', 1, true, 'ACTIVE', 'EXPLICIT_PIN_ALLOWLIST', 10000, 900);
insert into public.store_serviceable_pincodes (policy_id, postal_code, destination_state_code, is_active) values ('10000000-0000-0000-0000-000000000099', '600018', '33', true);
insert into public.customer_addresses (id, user_id, recipient_name, contact_mobile, line1, city, state, postal_code, label, is_default) values ('30000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000ad99', 'Concurrent Alice', '9876543299', 'Line 1', 'Chennai', 'Tamil Nadu', '600018', 'home', true);
insert into public.customer_carts (id, user_id, store_id) values ('40000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000ad99', 'store-concurrent');
insert into public.cart_lines (cart_id, user_id, offer_id, product_id, variant_id, quantity, observed_price_paise) values ('40000000-0000-0000-0000-000000000099', '00000000-0000-0000-0000-00000000ad99', 'offer-concurrent', 'prod-concurrent', 'var-concurrent', 1, 250000);
"@
  $setupPath = Join-Path $quoteEvidence 'sql_concurrency_setup.sql'
  [IO.File]::WriteAllText($setupPath, $setupSql, [Text.UTF8Encoding]::new($false))
  Invoke-QuoteSqlFile $setupPath 'sql_concurrency_setup.log'

  # Save an actual freshly issued synthetic SQL payload for offline Dart replay.
  $readySql = "begin; set local role authenticated; select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad99',true); select public.checkout_quote('store-concurrent','30000000-0000-0000-0000-000000000099','50000000-0000-0000-0000-000000000090'); commit;"
  $readyOutput = Invoke-QuoteScalar $readySql
  $readyJson = @($readyOutput -split "`n" | Where-Object { $_.StartsWith('{') })[-1]
  $readyJson | Set-Content (Join-Path $quoteEvidence 'sql_ready_contract.json')

  function Invoke-Overlap([string]$Name,[string]$First,[string]$Second,[string]$FirstFinish = 'commit') {
    $firstName = "quote-$Name-first"
    $secondName = "quote-$Name-second"
    $firstText = "\set ON_ERROR_STOP on`nbegin; set application_name='$firstName'; $First select pg_sleep(4); $FirstFinish;"
    $secondText = "\set ON_ERROR_STOP on`nbegin; set application_name='$secondName'; $Second commit;"
    [IO.File]::WriteAllText((Join-Path $quoteEvidence "sql_$Name-first.sql"),$firstText,[Text.UTF8Encoding]::new($false))
    [IO.File]::WriteAllText((Join-Path $quoteEvidence "sql_$Name-second.sql"),$secondText,[Text.UTF8Encoding]::new($false))
    Invoke-QuoteDocker @('cp',(Join-Path $quoteEvidence "sql_$Name-first.sql"),"${ContainerName}:/tmp/$Name-first.sql") 'sql_copy_first.log'
    Invoke-QuoteDocker @('cp',(Join-Path $quoteEvidence "sql_$Name-second.sql"),"${ContainerName}:/tmp/$Name-second.sql") 'sql_copy_second.log'
    $processes = @()
    $outputTasks = @()
    $errorTasks = @()
    try {
      foreach ($which in @('first','second')) {
        if ($which -eq 'second') {
          $sleeping=$false
          for ($i=0;$i -lt 40;$i++) {
            if ((Invoke-QuoteScalar "select count(*) from pg_stat_activity where application_name='$firstName' and wait_event='PgSleep'") -eq '1') { $sleeping=$true;break }
            Start-Sleep -Milliseconds 50
          }
          Assert-Quote $sleeping "$Name first transaction reached overlap"
        }
        $proc=[System.Diagnostics.Process]::new()
        $proc.StartInfo.FileName=$script:GateDocker
        $proc.StartInfo.Arguments="--context desktop-linux exec $ContainerName psql -h /var/run/postgresql -U postgres -d postgres -v ON_ERROR_STOP=1 -f /tmp/$Name-$which.sql"
        $proc.StartInfo.UseShellExecute=$false
        $proc.StartInfo.CreateNoWindow=$true
        $proc.StartInfo.RedirectStandardOutput=$true
        $proc.StartInfo.RedirectStandardError=$true
        $proc.Start() | Out-Null
        $processes += $proc
        $outputTasks += $proc.StandardOutput.ReadToEndAsync()
        $errorTasks += $proc.StandardError.ReadToEndAsync()
      }
      $blocked=$false
      for ($i=0;$i -lt 40;$i++) {
        if ((Invoke-QuoteScalar "select count(*) from pg_stat_activity b join pg_stat_activity a on a.pid=any(pg_blocking_pids(b.pid)) where b.application_name='$secondName' and a.application_name='$firstName' and b.wait_event_type='Lock'") -eq '1') { $blocked=$true;break }
        Start-Sleep -Milliseconds 50
      }
      Assert-Quote $blocked "$Name second backend observed blocked by first"
      for ($i=0;$i -lt 2;$i++) {
        if (-not $processes[$i].WaitForExit(15000)) { throw "$Name session timed out" }
        $outputTasks[$i].GetAwaiter().GetResult() | Set-Content (Join-Path $quoteEvidence "sql_$Name-$i.out")
        $errorTasks[$i].GetAwaiter().GetResult() | Set-Content (Join-Path $quoteEvidence "sql_$Name-$i.err")
        Assert-Quote ($processes[$i].ExitCode -eq 0) "$Name overlapping session $i succeeded"
      }
    } finally {
      foreach($proc in $processes) { if(-not $proc.HasExited) { $proc.Kill() }; $proc.Dispose() }
    }
  }
  $auth = "set local role authenticated; select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-00000000ad99',true);"
  $quotePrefix = "select public.checkout_quote('store-concurrent','30000000-0000-0000-0000-000000000099',"
  Invoke-Overlap 'supersession' "$auth $quotePrefix '50000000-0000-0000-0000-000000000091');" "$auth $quotePrefix '50000000-0000-0000-0000-000000000092');"
  Assert-Quote ((Invoke-QuoteScalar "select count(*) from public.checkout_quotes where user_id='00000000-0000-0000-0000-00000000ad99' and superseded_at is null") -eq '1') 'concurrent race leaves one current quote'
  Assert-Quote ((Invoke-QuoteScalar "select count(*) from public.checkout_quotes where request_id='50000000-0000-0000-0000-000000000091' and superseded_at is not null") -eq '1') 'concurrent race supersedes prior quote without collision'
  Invoke-Overlap 'same-key' "$auth $quotePrefix '50000000-0000-0000-0000-000000000093');" "$auth $quotePrefix '50000000-0000-0000-0000-000000000093');"
  Assert-Quote ((Invoke-QuoteScalar "select count(*) from public.checkout_quotes where request_id='50000000-0000-0000-0000-000000000093'") -eq '1') 'same-key overlapping requests persist exactly one quote'
  $firstPayload = Get-Content (Join-Path $quoteEvidence 'sql_same-key-0.out') | Where-Object { $_.Trim().StartsWith('{') } | ForEach-Object { $_ | ConvertFrom-Json }
  $secondPayload = Get-Content (Join-Path $quoteEvidence 'sql_same-key-1.out') | Where-Object { $_.Trim().StartsWith('{') } | ForEach-Object { $_ | ConvertFrom-Json }
  Assert-Quote ($firstPayload.quote_id -eq $secondPayload.quote_id -and $firstPayload.expires_at -eq $secondPayload.expires_at) 'same-key overlap returns identical quote and TTL'

  # Status may block on revisions until after TTL even when writer rolls back.
  Invoke-QuoteScalar "begin; $auth $quotePrefix '50000000-0000-0000-0000-000000000098'); commit;" | Out-Null
  Invoke-QuoteScalar "update public.checkout_quotes set expires_at=clock_timestamp()+interval '2 seconds' where request_id='50000000-0000-0000-0000-000000000098'" | Out-Null
  Invoke-Overlap 'expiry-rollback' "update public.store_delivery_policies set base_fee_paise=10002 where store_id='store-concurrent';" "$auth select public.checkout_quote_status((select id from public.checkout_quotes where request_id='50000000-0000-0000-0000-000000000098'));" 'rollback'
  $expiryResponse = Get-Content (Join-Path $quoteEvidence 'sql_expiry-rollback-1.out') | Where-Object { $_.Trim().StartsWith('{') } | ForEach-Object { $_ | ConvertFrom-Json }
  Assert-Quote ($expiryResponse.status -eq 'QUOTE_EXPIRED') 'status blocked beyond TTL rejects expired quote after writer rollback'

  $mutations = @(
    @('cart',"$auth select public.cart_mutate('set_quantity',gen_random_uuid(),'offer-concurrent','var-concurrent',2,null);",'50000000-0000-0000-0000-000000000094'),
    @('address',"update public.customer_addresses set line2='Changed apartment' where id='30000000-0000-0000-0000-000000000099';",'50000000-0000-0000-0000-000000000095'),
    @('policy',"update public.store_delivery_policies set base_fee_paise=10001 where store_id='store-concurrent';",'50000000-0000-0000-0000-000000000096'),
    @('delete',"$auth select public.address_delete('30000000-0000-0000-0000-000000000099');",'50000000-0000-0000-0000-000000000097')
  )
  foreach($case in $mutations) {
    $caseName=$case[0]; $request=$case[2]
    Invoke-Overlap $caseName "$auth $quotePrefix '$request');" $case[1]
    $status=Invoke-QuoteScalar "begin; $auth select public.checkout_quote_status((select id from public.checkout_quotes where request_id='$request')); commit;"
    Assert-Quote ($status -match 'QUOTE_INVALIDATED') "$caseName commit invalidates prior quote"
    $replay=Invoke-QuoteScalar "begin; $auth $quotePrefix '$request'); commit;"
    Assert-Quote ($replay -match 'REQUEST_CONFLICT') "$caseName commit conflicts with retained request"
  }

  # Additional approved minimal variantless fixture and actual clock expiry.
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'checkout_gate_c_minimal_local_only.sql') 'sql_minimal.log'
  $gateExpirySql="select greatest(0,extract(epoch from(expires_at-clock_timestamp()))) from public.checkout_quotes where request_id='c0100000-0000-4000-8000-000000000011' and user_id='00000000-0000-0000-0000-00000000ad77'"
  $gateWaitDeadline=[DateTime]::UtcNow.AddSeconds(75)
  do{
    $gateSeconds=Invoke-QuoteScalar $gateExpirySql
    if($gateSeconds -notmatch '^\d+(\.\d+)?$'){throw 'Missing wall-clock expiry probe'}
    if([decimal]$gateSeconds -eq 0){break}
    if([DateTime]::UtcNow -gt $gateWaitDeadline){throw 'Wall-clock expiry wait timed out'}
    Start-Sleep -Seconds 3
  }while($true)
  Invoke-QuoteSqlFile (Join-Path $PSScriptRoot 'checkout_gate_c_expiry_local_only.sql') 'sql_expiry.log'

  # Summary counts (recovery reruns are explicitly separate).
  $counts = @('sql_tests.log', 'sql_recovery_tests.log', 'sql_rollback.log', 'sql_concurrency.log', 'sql_cart_regression.log', 'sql_address_regression.log','sql_minimal.log','sql_expiry.log') | ForEach-Object {
    $_ + ': ' + (Select-String -Path (Join-Path $quoteEvidence $_) -Pattern 'PASS:').Count
  }
  $counts | Set-Content (Join-Path $quoteEvidence 'sql_counts.log')
  Write-Host "Proposal 010 Test Suite Results:"
  $counts | ForEach-Object { Write-Host "  $_" }

} finally {
  Write-Host "Retaining isolated container for review: $ContainerName"
  $gateAfterState=@(foreach($id in $gateOriginalIds){$x=(docker inspect $id|ConvertFrom-Json)[0];[pscustomobject]@{Id=$x.Id;Name=$x.Name;Status=$x.State.Status;StartedAt=$x.State.StartedAt;FinishedAt=$x.State.FinishedAt;Restarts=$x.RestartCount;Mounts=$x.Mounts;Image=$x.Image}})
  $gateAfterState|ConvertTo-Json -Depth 12|Set-Content (Join-Path $quoteEvidence 'existing_containers_after.json')
  if(($gateOriginalState|ConvertTo-Json -Depth 12 -Compress) -cne ($gateAfterState|ConvertTo-Json -Depth 12 -Compress)){throw 'Existing Docker configuration/state changed; inspect evidence'}
  $gateAfterVolumes=@(docker volume ls -q|Sort-Object)
  if(($gateOriginalVolumes -join "`n") -cne ($gateAfterVolumes -join "`n")){throw 'Named volume inventory changed'}
  $gateLocalAfter=(docker exec myoon-local-postgres psql -h /var/run/postgresql -U supabase_admin -d postgres -At -v ON_ERROR_STOP=1 -c $gateBaselineSql) -join "`n"
  if($LASTEXITCODE -ne 0 -or $gateLocalAfter -cne $gateLocalBefore){throw 'Persistent harmless baseline changed or unreadable'}
  [pscustomobject]@{OriginalContainersUnchanged=$true;NamedVolumesUnchanged=$true;PersistentDummyUnchanged=$true;HostedConnections=0}|ConvertTo-Json|Set-Content (Join-Path $quoteEvidence 'preservation.json')
}
