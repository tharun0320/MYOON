param([switch]$Setup,[switch]$Regression)
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$evidence=Join-Path $root 'artifacts/orders_atomic'
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker overrides prohibited'}
if((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$evidence/container.txt").Trim()
if($c -notmatch '^myoon-orders-atomic-[0-9]+$'){throw 'Wrong test target'}
$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($i.Id -ne (Get-Content "$evidence/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
$database=if($Regression){'myoon_atomic_regression_v3'}else{'postgres'}
function Run([string]$path,[string]$log){
 docker --context desktop-linux cp $path "${c}:/tmp/run.sql" *> $null
 if($LASTEXITCODE){throw 'copy failed'}
 docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $database -v ON_ERROR_STOP=1 -f /tmp/run.sql *> "$evidence/$log"
 if($LASTEXITCODE){throw "SQL failed: $log"}
}
if($Setup -and $Regression){throw 'Choose setup or regression'}
if($Regression){
 docker --context desktop-linux exec $c createdb -h /var/run/postgresql -U postgres myoon_atomic_regression_v3
 if($LASTEXITCODE){throw 'Refuse an existing regression database'}
 # Schema only, from this synthetic container's platform Auth baseline; no rows exported.
 docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $database -v ON_ERROR_STOP=1 -c 'create schema extensions; create extension if not exists pgcrypto with schema extensions; create extension if not exists "uuid-ossp" with schema extensions;'
 if($LASTEXITCODE){throw 'Local extension bootstrap failed'}
 docker --context desktop-linux exec $c sh -c "pg_dump -h /var/run/postgresql -U postgres -d postgres --schema-only --schema=auth --no-owner --no-privileges | sed '/^CREATE TRIGGER .*public.create_customer_profile()/d' > /tmp/local-auth-ddl.sql"
 if($LASTEXITCODE){throw 'Local Auth DDL extraction failed'}
 docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $database -v ON_ERROR_STOP=1 -f /tmp/local-auth-ddl.sql *> "$evidence/auth_schema_bootstrap.log"
 if($LASTEXITCODE){throw 'Local Auth DDL restore failed'}
 docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $database -c 'grant usage on schema auth to anon,authenticated;'
}
if($Setup -or $Regression){
 for($n=0;$n -lt 60;$n++){docker --context desktop-linux exec $c pg_isready -h /var/run/postgresql -U postgres *> $null;if(!$LASTEXITCODE){break};Start-Sleep -Milliseconds 500}
 foreach($name in @(
 '20261029172036_create_profiles','20261104060738_home_catalog',
 '20261105085901_store_hours_exception_fix','20261105183422_search_catalog',
 '20261106053715_search_stores','20261106175528_product_details',
 '20261107071409_cart','20261107135333_customer_addresses','20261109122703_checkout_quotes')){
   $file="$root/supabase/migrations/$name.sql"
   if(-not(Test-Path -LiteralPath $file)){throw 'Missing approved baseline migration'}
   Run $file "$name.log"
 }
 Run "$root/supabase/proposals/011_orders_foundation.sql" 'foundation.log'
 Run "$root/supabase/proposals/011_atomic_order_creation.sql" 'creation_proposal.log'
 if($Setup){Run "$root/supabase/tests/orders_atomic_fixtures_local_only.sql" 'fixtures.log'}
 if($Regression){
   foreach($name in @('orders_foundation_local_only','cart_local_only','customer_addresses_local_only','checkout_quotes_local_only')){
     Run "$root/supabase/tests/$name.sql" "regression_$name.log"
     Write-Host "PASS $name"
   }
 }
}else{
 Run "$root/supabase/tests/orders_atomic_local_only.sql" 'tests.log'
}
Write-Host 'PASS local SQL execution; container retained, no hosted connection.'
