$ErrorActionPreference='Stop';$root=(Resolve-Path "$PSScriptRoot/../..").Path;$ev="$root/artifacts/orders_hardening"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$ev/container.txt").Trim();$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($c -notmatch '^myoon-hardening-[0-9]+$' -or $i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none'){throw 'Isolation failed'}
function Q([string]$db,[string]$sql){$r=& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U supabase_admin -d $db -At -v ON_ERROR_STOP=1 -c $sql 2>&1;if($LASTEXITCODE){throw ($r -join "`n")};return ($r -join "`n").Trim()}
$db='before_deadlock_'+(Get-Date -Format HHmmssfff)
try{Q template1 'alter database postgres allow_connections false'|Out-Null;Q template1 "select pg_terminate_backend(pid) from pg_stat_activity where datname='postgres'"|Out-Null
 & docker --context desktop-linux exec $c createdb -h /var/run/postgresql -U postgres --maintenance-db=template1 -T postgres $db
 if($LASTEXITCODE){throw 'Clone failed'}
}finally{Q template1 'alter database postgres allow_connections true'|Out-Null}
Q $db "insert into public.delivery_offers(id,order_id,partner_id,wave_number,distance_meters,expires_at) values('bf000000-0000-0000-0000-000000000001','f1000001-0000-0000-0000-000000000001','d1000000-0000-0000-0000-000000000001',1,10,clock_timestamp()-interval '1 second');"|Out-Null
$sql1=@'
\set ON_ERROR_STOP on
\set VERBOSITY verbose
begin;set application_name='before_claim';set local statement_timeout='12s';
select 1 from public.orders where id='f1000001-0000-0000-0000-000000000001' for update;
select pg_sleep(3);
set local role authenticated;
select set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
select public.order_claim_delivery('bf000000-0000-0000-0000-000000000001');commit;
'@
$sql2=@'
\set ON_ERROR_STOP on
\set VERBOSITY verbose
begin;set application_name='before_expire';set local statement_timeout='12s';
select orders_private.expire_stale_offers('f1000001-0000-0000-0000-000000000001',50);commit;
'@
foreach($n in 1,2){$s=if($n -eq 1){$sql1}else{$sql2};Set-Content "$ev/before_deadlock_$n.sql" $s;& docker --context desktop-linux cp "$ev/before_deadlock_$n.sql" "${c}:/tmp/before_deadlock_$n.sql" *> $null;if($LASTEXITCODE){throw 'copy failed'}}
$docker=(Get-Command docker).Source
$p1=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f','/tmp/before_deadlock_1.sql') -RedirectStandardOutput "$ev/before_deadlock_1.out" -RedirectStandardError "$ev/before_deadlock_1.err"
$ready=$false
for($n=0;$n -lt 30;$n++){if((Q $db "select count(*) from pg_stat_activity where datname='$db' and application_name='before_claim' and wait_event='PgSleep'") -eq '1'){$ready=$true;break};Start-Sleep -Milliseconds 100}
if(!$ready){throw 'First worker failed'}
$p2=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f','/tmp/before_deadlock_2.sql') -RedirectStandardOutput "$ev/before_deadlock_2.out" -RedirectStandardError "$ev/before_deadlock_2.err"
$blocked=$false
for($n=0;$n -lt 20;$n++){$proof=Q $db "select json_build_object('blocked_pid',b.pid,'blocker_pid',a.pid) from pg_stat_activity b join pg_stat_activity a on a.pid=any(pg_blocking_pids(b.pid)) where b.datname='$db' and b.application_name='before_expire' and a.application_name='before_claim'";if($proof){$proof|Set-Content "$ev/before_deadlock_overlap.json";$blocked=$true;break};Start-Sleep -Milliseconds 100}
if(!$p1.WaitForExit(15000) -or !$p2.WaitForExit(15000)){throw 'Timeout'}
$err=(Get-Content "$ev/before_deadlock_1.err" -Raw)+(Get-Content "$ev/before_deadlock_2.err" -Raw)
if(!$blocked -or $err -notmatch '40P01.*deadlock detected'){throw 'Baseline deadlock was not reproduced'}
@{database=$db;blocked=$true;sqlstate='40P01';finding='Expiration locked offer before notification FK waited on order held by claim'}|ConvertTo-Json|Set-Content "$ev/before_deadlock_result.json"
Write-Host 'REPRODUCED: real 40P01 expiration/claim deadlock; isolated baseline database retained.'
