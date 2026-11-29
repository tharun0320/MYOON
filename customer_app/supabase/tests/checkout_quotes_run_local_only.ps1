param([string]$ContainerName = ('myoon-quote-local-' + (Get-Date -Format 'yyyyMMddHHmmss')))
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$quoteRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$quoteEvidence = Join-Path $quoteRoot 'artifacts/checkout_contract_fixes'
New-Item -ItemType Directory -Force $quoteEvidence | Out-Null

if ($ContainerName -notmatch '^myoon-quote-local-[a-z0-9-]+$') {
  throw 'Only a dedicated local quote container is allowed'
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
  $quotePsqlArgs = @('exec', $ContainerName, 'psql', '-U', 'postgres', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1')
  if ($quoteLeaf -like '*_customer_addresses.sql' -or $quoteLeaf -like '*_cart.sql' -or $quoteLeaf -eq '010_checkout_quotes.sql') {
    $quotePsqlArgs += '-1'
  }
  $quotePsqlArgs += @('-f', "/tmp/$quoteLeaf")
  Invoke-QuoteDocker $quotePsqlArgs $LogName
}

function Invoke-QuoteScalar([string]$Sql) {
  $prevEap = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  $quoteResult = & docker exec $ContainerName psql -U postgres -d postgres -At -v ON_ERROR_STOP=1 -c $Sql 2>&1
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
Invoke-QuoteDocker @('run', '-d', '--name', $ContainerName, '-e', 'POSTGRES_PASSWORD=local-quote-only', 'public.ecr.aws/supabase/postgres:17.11.0.006') 'sql_container.log'

try {
  $containerInfo = (& docker inspect $ContainerName | ConvertFrom-Json)[0]
  if ($containerInfo.Config.Image -ne 'public.ecr.aws/supabase/postgres:17.11.0.006' -or
      $containerInfo.HostConfig.PortBindings.PSObject.Properties.Count -gt 0 -or
      @($containerInfo.Mounts | Where-Object { $_.Type -eq 'bind' }).Count -gt 0) {
    throw 'Expected dedicated local image without published ports or host mounts'
  }
  $quoteReady = $false
  for ($attempt = 0; $attempt -lt 60; $attempt++) {
    & docker exec $ContainerName pg_isready -h 127.0.0.1 -U postgres *> $null
    if ($LASTEXITCODE -eq 0) { $quoteReady = $true; break }
    Start-Sleep -Milliseconds 500
  }
  if (-not $quoteReady) { throw 'Disposable local PostgreSQL did not become ready' }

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
        $proc.StartInfo.FileName='docker'
        $proc.StartInfo.Arguments="exec $ContainerName psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f /tmp/$Name-$which.sql"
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

  # Summary counts
  $counts = @('sql_tests.log', 'sql_recovery_tests.log', 'sql_rollback.log', 'sql_concurrency.log', 'sql_cart_regression.log', 'sql_address_regression.log') | ForEach-Object {
    $_ + ': ' + (Select-String -Path (Join-Path $quoteEvidence $_) -Pattern 'PASS:').Count
  }
  $counts | Set-Content (Join-Path $quoteEvidence 'sql_counts.log')
  Write-Host "Proposal 010 Test Suite Results:"
  $counts | ForEach-Object { Write-Host "  $_" }

} finally {
  Write-Host "Stopping and cleaning up container: $ContainerName..."
  & docker stop $ContainerName *> $null
  & docker rm $ContainerName *> $null
}
