param([switch]$BootstrapClean,[string]$Database='postgres',[switch]$ResumeSetup,[switch]$Initialize,[switch]$Regression,[string]$SqlFile,[string]$LogName='focused.log')
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$ev=Join-Path $root 'artifacts/orders_delivery_completion'
if($Database -ne 'postgres' -and $Database -notmatch '^completion_clean_[0-9]+$'){throw 'Unexpected local database name'}
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker overrides prohibited'}
if((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
function D([string[]]$a){$o=& docker --context desktop-linux @a 2>&1;if($LASTEXITCODE){throw ($o -join "`n")};return $o}
New-Item -ItemType Directory -Force $ev | Out-Null
if($Initialize){
 $c='myoon-delivery-completion-'+(Get-Date -Format yyyyMMddHHmmss)
 if(@(D @('ps','-a','--format','{{.Names}}')) -contains $c){throw 'Name occupied'}
 D @('ps','-a','--format','{{.ID}} {{.Names}} {{.Status}}') | Set-Content "$ev/containers_before.txt"
 $priorPassword=$env:POSTGRES_PASSWORD
 try{
  $env:POSTGRES_PASSWORD=[guid]::NewGuid().ToString('N')+[guid]::NewGuid().ToString('N')
  D @('run','-d','--pull=never','--name',$c,'--network','none','--tmpfs','/var/lib/postgresql/data:rw,nosuid,nodev,size=1024m','-e','POSTGRES_PASSWORD','public.ecr.aws/supabase/postgres:17.11.0.006','postgres','-D','/etc/postgresql','-c','listen_addresses=','-c','unix_socket_directories=/var/run/postgresql') | Set-Content "$ev/container_id.txt"
 }finally{$env:POSTGRES_PASSWORD=$priorPassword}
 $c | Set-Content "$ev/container.txt"
}else{$c=(Get-Content "$ev/container.txt").Trim()}
if($c -notmatch '^myoon-delivery-completion-[0-9]+$'){throw 'Unexpected target'}
$i=(D @('inspect',$c)|ConvertFrom-Json)[0]
if($i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
function Run([string]$path,[string]$log){
 D @('cp',$path,"${c}:/tmp/test.sql") | Out-Null
 $sqlArgs=@('exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$Database,'-v','ON_ERROR_STOP=1');if($path -match '[/\\](proposals|migrations)[/\\]'){$sqlArgs+='-1'};$sqlArgs+=@('-f','/tmp/test.sql')
 try{D $sqlArgs | Set-Content "$ev/$log"}catch{$_ | Out-File "$ev/$log";throw "SQL failed: $log"}
 Write-Host "PASS $log"
}
if($BootstrapClean){
 if($Database -notmatch '^completion_clean_[0-9]+$'){throw 'Require fresh synthetic regression database name'}
 D @('exec',$c,'createdb','-h','/var/run/postgresql','-U','postgres',$Database) | Out-Null
 D @('exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$Database,'-v','ON_ERROR_STOP=1','-c','create schema extensions; create extension pgcrypto with schema extensions; create extension "uuid-ossp" with schema extensions;') | Out-Null
 D @('exec',$c,'pg_dump','-h','/var/run/postgresql','-U','postgres','-d','postgres','--schema-only','--schema=auth','--no-owner','--no-privileges','-f','/tmp/rider-raw-auth.sql') | Out-Null
 D @('exec',$c,'sh','-c',"sed '/^CREATE TRIGGER .*public.create_customer_profile()/d' /tmp/rider-raw-auth.sql > /tmp/rider-local-auth-ddl.sql") | Out-Null
 D @('exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$Database,'-v','ON_ERROR_STOP=1','-f','/tmp/rider-local-auth-ddl.sql') | Set-Content "$ev/clean_auth_bootstrap.log"
 D @('exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$Database,'-c','grant usage on schema auth to anon,authenticated;') | Out-Null
}
if($Initialize -or $ResumeSetup -or $BootstrapClean){
 $ready=$false
 for($n=0;$n -lt 60;$n++){& docker --context desktop-linux exec $c pg_isready -h /var/run/postgresql -U postgres *> $null;if(!$LASTEXITCODE -and ((D @('logs',$c)) -join '') -match 'PostgreSQL init process complete'){$ready=$true;break};Start-Sleep -Milliseconds 500}
 if(!$ready){throw 'Startup timeout'}
 D @('exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-Atc','select version()') | Set-Content "$ev/version.txt"
 foreach($name in @('20261029172036_create_profiles','20261104060738_home_catalog','20261105085901_store_hours_exception_fix','20261105183422_search_catalog','20261106053715_search_stores','20261106175528_product_details','20261107071409_cart','20261107135333_customer_addresses','20261109122703_checkout_quotes')){if($ResumeSetup -and $name -eq '20261029172036_create_profiles'){continue};Run "$root/supabase/migrations/$name.sql" "$name.log"}
 foreach($name in @('011_orders_foundation','011_atomic_order_creation','012_order_history_and_details','013_order_cancellation','014_seller_fulfillment','015_dispatch_foundation','016_rider_acceptance','017_dispatch_fallback_and_notifications','018_verified_boutique_handover','019_verified_delivery_cod')){Run "$root/supabase/proposals/$name.sql" "$name.log"}
}
if($Regression){
 foreach($name in @('dispatch_foundation','seller_fulfillment','order_cancellation','order_history','orders_foundation','cart','customer_addresses','checkout_quotes')){Run "$root/supabase/tests/${name}_local_only.sql" "regression_$name.log"}
}
if($SqlFile){Run (Join-Path $root $SqlFile) $LogName}
Write-Host "Local container retained: $c. No hosted connection."







