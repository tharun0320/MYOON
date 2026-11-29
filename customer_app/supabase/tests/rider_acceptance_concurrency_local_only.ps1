$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$ev="$root/artifacts/orders_rider_acceptance"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker overrides prohibited'}
if((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$ev/container.txt").Trim()
$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($c -notmatch '^myoon-rider-acceptance-[0-9]+$' -or $i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
function Q([string]$db,[string]$sql){$r=& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U supabase_admin -d $db -At -v ON_ERROR_STOP=1 -c $sql 2>&1;if($LASTEXITCODE){throw ($r -join "`n")};return ($r -join "`n").Trim()}
$a='d1000000-0000-0000-0000-000000000001';$b='d1000000-0000-0000-0000-000000000002';$seller='c0000000-0000-0000-0000-000000000001';$customer='a0000000-0000-0000-0000-000000000001'
$o1='f1000001-0000-0000-0000-000000000001';$o2='f1000001-0000-0000-0000-000000000002';$o5='f1000001-0000-0000-0000-000000000005'
$fa='e1000000-0000-0000-0000-000000000001';$fb='e2000000-0000-0000-0000-000000000001';$fa2='e1000000-0000-0000-0000-000000000002';$f5='e1000000-0000-0000-0000-000000000005';$aid='ab000000-0000-0000-0000-000000000001'
function Auth([string]$uid,[string]$body){return "set local role authenticated; select set_config('request.jwt.claim.sub','$uid',true); $body"}
$cases=@(
 @{Name='same_order';First=(Auth $a "select public.order_claim_delivery('$fa');");Second=(Auth $b "select public.order_claim_delivery('$fb');");Want='ORDER_ALREADY_ASSIGNED';Count=1},
 @{Name='same_rider';First=(Auth $a "select public.order_claim_delivery('$fa');");Second=(Auth $a "select public.order_claim_delivery('$fa2');");Want='RIDER_BUSY';Count=1},
 @{Name='winning_retry';First=(Auth $a "select public.order_claim_delivery('$fa');");Second=(Auth $a "select public.order_claim_delivery('$fa');");Want='ALREADY_ASSIGNED';Count=1},
 @{Name='accept_then_revoke';First=(Auth $a "select public.order_claim_delivery('$fa');");Second=(Auth $customer "select public.order_revoke_delivery('$aid','race revoke');");Want='REVOKED';Count=0},
 @{Name='revoke_then_old_claim';Setup=(Auth $a "select public.order_claim_delivery('$fa');");First=(Auth $customer "select public.order_revoke_delivery('$aid','race revoke');");Second=(Auth $b "select public.order_claim_delivery('$fb');");Want='OFFER_INACTIVE';Count=0},
 @{Name='seller_ready_then_claim';First=(Auth $seller "select public.order_ready_for_delivery('$o5');");Second=(Auth $a "select public.order_claim_delivery('$f5');");Want='ASSIGNED';Count=1},
 @{Name='cancellation_then_claim';First="update public.orders set order_status='cancelled' where id='$o1';";Second=(Auth $a "select public.order_claim_delivery('$fa');");Want='ORDER_NOT_READY';Count=0},
 @{Name='expiry_during_lock_wait';First="select 1 from public.orders where id='$o1' for update;";Second=(Auth $a "select public.order_claim_delivery('$fa');");Want='OFFER_EXPIRED';Count=0;Expire=$true}
)
$results=@();$docker=(Get-Command docker).Source
foreach($case in $cases){
 $space=& docker --context desktop-linux exec $c df -m --output=avail /var/lib/postgresql/data
 if($LASTEXITCODE -or [int]$space[-1] -lt 64){throw 'Insufficient space for another retained synthetic clone; no cleanup attempted'}
 $db='rider_'+$case.Name+'_'+(Get-Date -Format HHmmssfff)
 # Freeze only the new synthetic source database while cloning; never other containers.
 if((Q 'template1' "select count(*) from pg_stat_activity where datname='postgres' and backend_type not in ('pg_cron launcher','pg_net 0.20.4 worker')") -ne '0'){throw 'Unexpected synthetic-source session'}
 try{
  Q 'template1' 'alter database postgres allow_connections false' | Out-Null
  Q 'template1' "select pg_terminate_backend(pid) from pg_stat_activity where datname='postgres'" | Out-Null
  & docker --context desktop-linux exec $c createdb -h /var/run/postgresql -U postgres --maintenance-db=template1 -T postgres $db
  if($LASTEXITCODE){throw 'Synthetic clone failed'}
 }finally{Q 'template1' 'alter database postgres allow_connections true' | Out-Null}
 if($LASTEXITCODE){throw 'Refuse occupied local case database'}
 Q $db @"
update public.rider_presence set last_seen_at=clock_timestamp();
insert into public.admin_users(user_id,role,is_active) values('$customer','support_admin',true);
insert into public.delivery_assignments(id,order_id,status) values('$aid','$o1','broadcast');
insert into public.delivery_offers(id,order_id,partner_id,wave_number,distance_meters,expires_at) values
('$fa','$o1','$a',1,10,clock_timestamp()+interval '30 sec'),
('$fb','$o1','$b',1,10,clock_timestamp()+interval '30 sec'),
('$fa2','$o2','$a',1,10,clock_timestamp()+interval '30 sec'),
('$f5','$o5','$a',1,10,clock_timestamp()+interval '30 sec');
"@ | Out-Null
 if($case.Setup){Q $db "begin; $($case.Setup) commit;" | Out-Null}
 if($case.Expire){Q $db "update public.delivery_offers set expires_at=clock_timestamp()+interval '2 seconds' where id='$fa';" | Out-Null}
 foreach($worker in 1,2){
  $body=if($worker -eq 1){$case.First}else{$case.Second}
  $pause=if($worker -eq 1){'select pg_sleep(4);'}else{''}
  $sql="\set ON_ERROR_STOP on`nbegin; set local statement_timeout='12s'; set application_name='rider_$worker'; $body $pause commit;"
  $file="$ev/$($case.Name)_$worker.sql";Set-Content $file $sql
  & docker --context desktop-linux cp $file "${c}:/tmp/$($case.Name)_$worker.sql" *> $null
  if($LASTEXITCODE){throw 'Worker copy failed'}
 }
 $p1=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/$($case.Name)_1.sql") -RedirectStandardOutput "$ev/$($case.Name)_1.out" -RedirectStandardError "$ev/$($case.Name)_1.err"
 $sleeping=$false
 for($n=0;$n -lt 30;$n++){if((Q $db "select count(*) from pg_stat_activity where datname='$db' and application_name='rider_1' and wait_event='PgSleep'") -eq '1'){$sleeping=$true;break};Start-Sleep -Milliseconds 100}
 if(!$sleeping){throw "First worker failed: $($case.Name)"}
 $p2=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/$($case.Name)_2.sql") -RedirectStandardOutput "$ev/$($case.Name)_2.out" -RedirectStandardError "$ev/$($case.Name)_2.err"
 $overlap=$false
 for($n=0;$n -lt 25;$n++){
  $lockEvidence=Q $db "select json_build_object('blocked_pid',b.pid,'blocker_pid',a.pid,'wait',b.wait_event_type) from pg_stat_activity b join pg_stat_activity a on a.pid=any(pg_blocking_pids(b.pid)) where b.datname='$db' and b.application_name='rider_2' and a.application_name='rider_1' and b.wait_event_type='Lock'"
  if($lockEvidence){$lockEvidence | Set-Content "$ev/$($case.Name)_overlap.json";$overlap=$true;break};Start-Sleep -Milliseconds 100
 }
 if(!$p1.WaitForExit(15000) -or !$p2.WaitForExit(15000)){throw 'Worker timeout; evidence retained'}
 if(!$overlap -or $p1.ExitCode -ne 0 -or $p2.ExitCode -ne 0){throw "Failed overlap/worker: $($case.Name)"}
 $out=Get-Content "$ev/$($case.Name)_2.out" -Raw
 if($out -notmatch ('"(?:code|status)":\s*"'+$case.Want+'"')){throw "Unexpected second result: $($case.Name)"}
 $count=Q $db "select count(*) from public.delivery_assignments where order_id in ('$o1','$o2','$o5') and status='assigned'"
 if($count -ne [string]$case.Count){throw 'Active assignment count failed'}
 $integrity=Q $db "select not exists(select 1 from public.delivery_assignments where status='assigned' and order_id in ('$o1','$o2','$o5') group by partner_id having count(*)>1) and not exists(select 1 from public.delivery_assignments where status in ('broadcast','assigned') group by order_id having count(*)>1) and not exists(select 1 from orders_private.delivery_assignment_events group by assignment_id,event_type having count(*)>1) and not exists(select 1 from public.orders where order_status='out_for_delivery')"
 if($integrity -ne 't'){throw 'Constraint/audit/status integrity failed'}
 $results+=@{case=$case.Name;overlap=$true;result=$case.Want;assertions=4;failed=0;database=$db}
 Write-Host "PASS $($case.Name): overlap + response + count + integrity"
}
$results | ConvertTo-Json -Depth 4 | Set-Content "$ev/concurrency_results.json"
Write-Host 'PASS: 8 independent-session races; 32 assertions. All synthetic case databases/container retained.'


