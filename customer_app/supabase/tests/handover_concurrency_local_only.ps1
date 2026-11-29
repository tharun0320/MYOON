$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path
$ev="$root/artifacts/orders_handover"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker overrides prohibited'}
if((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$ev/container.txt").Trim()
$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($c -notmatch '^myoon-handover-[0-9]+$' -or $i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
function Q([string]$db,[string]$sql){$r=& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U supabase_admin -d $db -At -v ON_ERROR_STOP=1 -c $sql 2>&1;if($LASTEXITCODE){throw ($r -join "`n")};return ($r -join "`n").Trim()}
$a='d1000000-0000-0000-0000-000000000001';$b='d1000000-0000-0000-0000-000000000002';$seller='c0000000-0000-0000-0000-000000000001';$customer='a0000000-0000-0000-0000-000000000001'
$o1='f1000001-0000-0000-0000-000000000001';$o2='f1000001-0000-0000-0000-000000000002';$o5='f1000001-0000-0000-0000-000000000005'
$fa='e1000000-0000-0000-0000-000000000001';$fb='e2000000-0000-0000-0000-000000000001';$fa2='e1000000-0000-0000-0000-000000000002';$f5='e1000000-0000-0000-0000-000000000005';$aid='ab000000-0000-0000-0000-000000000001'
function Auth([string]$uid,[string]$body){return "set local role authenticated; select set_config('request.jwt.claim.sub','$uid',true); $body"}
$cases=@(
 @{Name='duplicate_pickup';FirstKind='pickup';SecondKind='pickup';Want='ALREADY_PICKED_UP';Pickup=1;State='out_for_delivery'},
 @{Name='pickup_then_revoke';FirstKind='pickup';SecondKind='revoke';Want='ASSIGNMENT_NOT_RELEASABLE';Pickup=1;State='out_for_delivery'},
 @{Name='revoke_then_pickup';FirstKind='revoke';SecondKind='pickup';Want='ASSIGNMENT_INACTIVE';Pickup=0;State='ready_for_delivery'},
 @{Name='pickup_then_withdraw';FirstKind='pickup';SecondKind='withdraw';Want='ASSIGNMENT_NOT_RELEASABLE';Pickup=1;State='out_for_delivery'},
 @{Name='withdraw_then_pickup';FirstKind='withdraw';SecondKind='pickup';Want='ASSIGNMENT_INACTIVE';Pickup=0;State='ready_for_delivery'},
 @{Name='status_then_pickup';FirstKind='cancel';SecondKind='pickup';Want='ASSIGNMENT_INACTIVE';Pickup=0;State='cancelled'},
 @{Name='expiry_during_wait';FirstKind='lock';SecondKind='pickup';Want='HANDOVER_EXPIRED';Pickup=0;State='ready_for_delivery'},
 @{Name='pickup_then_seller';FirstKind='pickup';SecondKind='seller';Want='EXPECTED_40001';Pickup=1;State='out_for_delivery'}
)
function Body([string]$kind,[string]$h){
 switch($kind){
 'pickup' {return (Auth $a "select public.rider_confirm_handover('$h');")}
 'revoke' {return (Auth $customer "select public.order_revoke_delivery('$aid','synthetic race revoke');")}
 'withdraw' {return (Auth $a "select public.rider_withdraw_delivery('$aid','synthetic race withdrawal');")}
 'cancel' {return "update public.orders set order_status='cancelled' where id='$o1';"}
 'lock' {return "select 1 from public.orders where id='$o1' for update;"}
 'seller' {return (Auth $seller ("do `$`$ begin perform public.order_pack('$o1'); raise exception 'unexpected stage advancement'; exception when serialization_failure then raise notice 'EXPECTED_40001'; end `$`$;"))}
 default {throw 'Unknown race action'}
 }
}
$results=@();$docker=(Get-Command docker).Source
foreach($case in $cases){
 $space=& docker --context desktop-linux exec $c df -Pm /var/lib/postgresql/data
 if($LASTEXITCODE -or [int](($space[-1] -split '\s+')[3]) -lt 64){throw 'Insufficient space for another retained synthetic clone; no cleanup attempted'}
 $db='handover_'+$case.Name+'_'+(Get-Date -Format HHmmssfff)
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
 Q $db "begin; $(Auth $a "select public.order_claim_delivery('$fa');") commit;" | Out-Null
 $h=Q $db "begin; $(Auth $seller "select public.order_acknowledge_handover('$o1','$aid',gen_random_uuid())->>'handover_id';") commit;"
 $h=([regex]::Match($h,'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}')).Value
 # The setup output also contains auth UID; select the durable handover directly instead.
 $h=Q $db "select id from orders_private.delivery_handover_requests where assignment_id='$aid'"
 if($case.FirstKind -eq 'lock'){Q $db "update orders_private.delivery_handover_requests set acknowledged_at=clock_timestamp()-interval '1 sec',expires_at=clock_timestamp()+interval '2 seconds' where id='$h';" | Out-Null}
 $case.First=Body $case.FirstKind $h
 $case.Second=Body $case.SecondKind $h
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
 if(($out+(Get-Content "$ev/$($case.Name)_2.err" -Raw)) -notmatch [regex]::Escape($case.Want)){throw "Unexpected second result: $($case.Name)"}
 $count=Q $db "select count(*) from orders_private.delivery_pickup_events where order_id='$o1'"
 if($count -ne [string]$case.Pickup){throw 'Pickup audit count failed'}
 $integrity=Q $db "select (select order_status='$($case.State)' from public.orders where id='$o1') and (select count(*)=$($case.Pickup) from public.order_status_events where order_id='$o1' and to_status='out_for_delivery') and not exists(select 1 from orders_private.delivery_pickup_events group by order_id having count(*)>1) and (select payment_status='pending_collection' and amount_paise=205000 from public.order_payments where order_id='$o1')"
 if($integrity -ne 't'){throw 'Timeline/payment/custody integrity failed'}
 $results+=@{case=$case.Name;overlap=$true;result=$case.Want;assertions=4;failed=0;database=$db}
 Write-Host "PASS $($case.Name): overlap + response + pickup count + integrity"
}
$results | ConvertTo-Json -Depth 4 | Set-Content "$ev/concurrency_results.json"
Write-Host 'PASS: 8 independent-session races; 32 assertions. All synthetic case databases/container retained.'





