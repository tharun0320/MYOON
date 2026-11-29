$ErrorActionPreference='Stop';$root=(Resolve-Path "$PSScriptRoot/../..").Path;$ev="$root/artifacts/orders_hardening"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$ev/container.txt").Trim();$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($c -notmatch '^myoon-hardening-[0-9]+$' -or $i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
function Q([string]$db,[string]$sql){$r=& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U supabase_admin -d $db -At -v ON_ERROR_STOP=1 -c $sql 2>&1;if($LASTEXITCODE){throw ($r -join "`n")};return ($r -join "`n").Trim()}
function RunFile([string]$db,[string]$sql,[string]$name){Set-Content "$ev/$name.sql" $sql;& docker --context desktop-linux cp "$ev/$name.sql" "${c}:/tmp/$name.sql" *> $null;if($LASTEXITCODE){throw 'copy failed'};& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $db -v ON_ERROR_STOP=1 -f "/tmp/$name.sql" *> "$ev/$name.log";if($LASTEXITCODE){throw "SQL setup failed: $name"}}
function Auth([string]$u,[string]$body){return "set local role authenticated;select set_config('request.jwt.claim.sub','$u',true);$body"}
$o='f1000001-0000-0000-0000-000000000001';$a='d1000000-0000-0000-0000-000000000001';$b='d1000000-0000-0000-0000-000000000002';$customer='a0000000-0000-0000-0000-000000000001';$f='fa700000-0000-0000-0000-000000000001'
$cases=@('expiry_skip_claim','expiry_before_claim','cron_skips_claim','parallel_cron','same_fallback','revoke_generation','transfer_competitors','registration_race','transfer_revocation','outbox_workers','enqueue_race','external_ack_crash','admin_recovery','presence_wait')
$results=@();$docker=(Get-Command docker).Source
foreach($name in $cases){
 $space=& docker --context desktop-linux exec $c df -Pm /var/lib/postgresql/data;if($LASTEXITCODE -or [int](($space[-1] -split '\s+')[3]) -lt 64){throw 'Insufficient clone space'}
 $db='harden_'+$name+'_'+(Get-Date -Format HHmmssfff)
 if((Q template1 "select count(*) from pg_stat_activity where datname='postgres' and backend_type not in ('pg_cron launcher','pg_net 0.20.4 worker')") -ne '0'){throw 'Unexpected source session'}
 try{Q template1 'alter database postgres allow_connections false'|Out-Null;Q template1 "select pg_terminate_backend(pid) from pg_stat_activity where datname='postgres'"|Out-Null
  & docker --context desktop-linux exec $c createdb -h /var/run/postgresql -U postgres --maintenance-db=template1 -T postgres $db
  if($LASTEXITCODE){throw 'Clone failed'}
 }finally{Q template1 'alter database postgres allow_connections true'|Out-Null}
 Q $db "update public.rider_presence set last_seen_at=clock_timestamp();insert into public.admin_users(user_id,role,is_active) values('$customer','support_admin',true);insert into public.delivery_offers(id,order_id,partner_id,wave_number,distance_meters,expires_at) values('$f','$o','$a',1,10,clock_timestamp()+interval '30 seconds');"|Out-Null
 $first='';$second='';$tail='';$expect='';$mode='blocked';$ending='commit;';$validate='false';$post=''
 $claim=Auth $a "select public.order_claim_delivery('$f');"
 $expire="select jsonb_build_object('expired',orders_private.expire_stale_offers('$o',50));"
 $enqueue="select jsonb_build_object('event_id',orders_private.enqueue_notification('concurrent-key','$o','$a','rider','push_only','test:hardening','rider_new_offer',jsonb_build_object('order_id','$o')));"
 switch($name){
 'expiry_skip_claim'{
  Q $db "update public.delivery_offers set expires_at=clock_timestamp()-interval '1 second' where id='$f'"|Out-Null
  $first="select 1 from public.orders where id='$o' for update;";$tail=$claim;$second=$expire;$expect='"expired": 0';$mode='overlap'
  $validate="select (select status='expired' from public.delivery_offers where id='$f') and not exists(select 1 from public.delivery_assignments where order_id='$o' and status='assigned')"
 }
 'expiry_before_claim'{
  Q $db "update public.delivery_offers set expires_at=clock_timestamp()-interval '1 second' where id='$f'"|Out-Null
  $first=$expire;$second=$claim;$expect='OFFER_INACTIVE';$validate="select (select status='expired' from public.delivery_offers where id='$f') and not exists(select 1 from public.delivery_assignments where order_id='$o' and status='assigned')"
 }
 'cron_skips_claim'{
  $first=$claim;$second='select public.dispatch_cron_tick(20);';$expect='orders_processed';$mode='overlap'
  $validate="select (select status='claimed' from public.delivery_offers where id='$f') and (select count(*)=1 from public.delivery_assignments where order_id='$o' and status='assigned')"
 }
 'parallel_cron'{
  $first='select public.dispatch_cron_tick(1);';$second=$first;$expect='orders_processed';$mode='overlap'
  $validate="select not exists(select 1 from public.delivery_offers group by order_id,partner_id,dispatch_generation,wave_number having count(*)>1)"
 }
 'same_fallback'{
  Q $db "update public.delivery_offers set status='cancelled' where order_id='$o';update public.orders set dispatch_generation=2 where id='$o'"|Out-Null
  $first="select orders_private.process_order_dispatch_fallback('$o');";$second=$first;$expect='WAITING_WAVE_1'
  $validate="select (select count(*)=5 from public.delivery_offers where order_id='$o' and dispatch_generation=2 and wave_number=1)"
 }
 'revoke_generation'{
  Q $db "begin;$claim commit;"|Out-Null
  $aid=Q $db "select id from public.delivery_assignments where order_id='$o' and status='assigned'"
  $first=Auth $customer "select public.order_revoke_delivery('$aid','synthetic revocation');";$second="select orders_private.process_order_dispatch_fallback('$o');";$expect='WAVE_1_DISPATCHED'
  $validate="select (select dispatch_generation=2 from public.orders where id='$o') and (select status='claimed' from public.delivery_offers where id='$f') and (select status='revoked' from public.delivery_assignments where id='$aid') and (select count(*)=5 from public.delivery_offers where order_id='$o' and dispatch_generation=2)"
 }
 'registration_race'{
  $first=Auth $a "select public.rider_register_device_token('synthetic-registration-race','android');";$second=Auth $b "select public.rider_register_device_token('synthetic-registration-race','android');";$expect='TOKEN_OWNERSHIP_REQUIRED'
  $validate="select count(*)=1 and bool_and(user_id='$a') from public.fcm_device_tokens where device_token='synthetic-registration-race'"
 }
 {$_ -in @('transfer_competitors','transfer_revocation')}{
  $setup=@'
begin;
create schema hardening_test;
revoke all on schema hardening_test from public;
create table hardening_test.transfer(secret text);
revoke all on hardening_test.transfer from public,anon,authenticated;
create function hardening_test.claim() returns jsonb language plpgsql security definer set search_path='' as $$
declare s text;begin select secret into s from hardening_test.transfer;return public.notification_claim_device_token('synthetic-transfer-race','android',s);end $$;
revoke all on function hardening_test.claim() from public;
grant usage on schema hardening_test to authenticated;
grant execute on function hardening_test.claim() to authenticated;
do $$ declare r jsonb;begin
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 perform public.rider_register_device_token('synthetic-transfer-race','android');
 r:=public.notification_release_device_token('synthetic-transfer-race',gen_random_uuid());
 insert into hardening_test.transfer values(r->>'transfer_secret');
end $$;commit;
'@
  RunFile $db $setup "${name}_setup"
  if($name -eq 'transfer_competitors'){
   $first=Auth $b 'select hardening_test.claim();';$second=Auth $customer 'select hardening_test.claim();';$expect='TRANSFER_USED'
   $validate="select (select user_id='$b' from public.fcm_device_tokens where device_token='synthetic-transfer-race') and (select count(*)=1 from orders_private.device_token_ownership_events)"
  }else{
   $first=Auth $a "select public.rider_unregister_device_token('synthetic-transfer-race');";$second=Auth $b 'select hardening_test.claim();';$expect='TRANSFER_INVALID'
   $validate="select (select user_id='$a' and not is_active from public.fcm_device_tokens where device_token='synthetic-transfer-race') and (select count(*)=0 from orders_private.device_token_ownership_events)"
  }
 }
 'enqueue_race'{
  $first=$enqueue;$second=$enqueue;$expect='event_id';$validate="select count(*)=1 from orders_private.notification_outbox where idempotency_key='concurrent-key'"
 }
 {$_ -in @('outbox_workers','external_ack_crash','admin_recovery')}{
  Q $db "update orders_private.notification_outbox set next_attempt_at=clock_timestamp()+interval '1 day';select orders_private.enqueue_notification('worker-event-1','$o','$a','rider','push_only','test:worker','rider_new_offer','{}');"|Out-Null
  $event=Q $db "select id from orders_private.notification_outbox where idempotency_key='worker-event-1'"
  if($name -eq 'outbox_workers'){
   Q $db "select orders_private.enqueue_notification('worker-event-2','$o','$a','rider','push_only','test:worker','rider_new_offer','{}');"|Out-Null
   $first='select orders_private.process_notification_outbox(1,false);';$second=$first;$expect='"delivered": 1';$mode='overlap'
   $validate="select (select count(*)=2 from orders_private.notification_outbox where idempotency_key like 'worker-event-%' and status='delivered') and (select count(*)=2 from orders_private.notification_delivery_attempts)"
  }elseif($name -eq 'admin_recovery'){
   Q $db "update orders_private.notification_outbox set status='abandoned',attempts=3 where id='$event'"|Out-Null
   $first=Auth $customer "select public.admin_retry_notification('$event','af700000-0000-0000-0000-000000000001','OPERATOR_REVIEWED');";$second=$first;$expect='REQUEUED'
   $validate="select (select recovery_generation=1 and attempts=0 and status='pending' from orders_private.notification_outbox where id='$event') and (select count(*)=1 from orders_private.notification_recovery_events)"
  }else{
   Q $db 'create schema hardening_test;create table hardening_test.transport_observations(event_id uuid);create table hardening_test.consumer_inbox(event_id uuid primary key);grant usage on schema hardening_test to postgres;grant select,insert on hardening_test.transport_observations,hardening_test.consumer_inbox to postgres;'|Out-Null
   $first='select orders_private.process_notification_outbox(1,false);';$ending='rollback;';$mode='overlap'
   $second="insert into hardening_test.transport_observations values('$event');insert into hardening_test.consumer_inbox values('$event') on conflict do nothing;select 'CONSUMER_RECEIVED';";$expect='CONSUMER_RECEIVED'
   $post="select orders_private.process_notification_outbox(1,false);insert into hardening_test.transport_observations values('$event');insert into hardening_test.consumer_inbox values('$event') on conflict do nothing;"
   $validate="select (select count(*)=2 from hardening_test.transport_observations) and (select count(*)=1 from hardening_test.consumer_inbox) and (select count(*)=1 from orders_private.notification_delivery_attempts) and (select status='delivered' and attempts=1 from orders_private.notification_outbox where id='$event')"
  }
 }
 'presence_wait'{
  Q $db "create schema hardening_test;create table hardening_test.mark(t timestamptz);insert into hardening_test.mark values(clock_timestamp()+interval '3 seconds');"|Out-Null
  $first=Auth $a 'select public.rider_update_presence(13.0415,80.2345,true);';$second=$first;$expect='SUCCESS'
  $validate="select (select last_seen_at>(select t from hardening_test.mark) and last_seen_at<=clock_timestamp() from public.rider_presence where user_id='$a')"
 }
 }
 if(!$first -or !$second -or $validate -eq 'false'){throw "Missing case body $name"}
 foreach($w in 1,2){
  $body=if($w -eq 1){$first}else{$second};$pause=if($w -eq 1){'select pg_sleep(4);'}elseif($mode -eq 'overlap'){'select pg_sleep(2);'}else{''};$end=if($w -eq 1){$ending}else{'commit;'};$after=if($w -eq 1){$tail}else{''}
  Set-Content "$ev/${name}_$w.sql" "\set ON_ERROR_STOP on`n\set VERBOSITY verbose`nbegin;set local statement_timeout='12s';set application_name='hardening_$w';$body $pause $after $end"
  & docker --context desktop-linux cp "$ev/${name}_$w.sql" "${c}:/tmp/${name}_$w.sql" *> $null;if($LASTEXITCODE){throw 'copy failed'}
 }
 $p1=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/${name}_1.sql") -RedirectStandardOutput "$ev/${name}_1.out" -RedirectStandardError "$ev/${name}_1.err"
 $sleeping=$false;for($n=0;$n -lt 30;$n++){if((Q $db "select count(*) from pg_stat_activity where datname='$db' and application_name='hardening_1' and wait_event='PgSleep'") -eq '1'){$sleeping=$true;break};Start-Sleep -Milliseconds 100};if(!$sleeping){throw "First worker failed $name"}
 $p2=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/${name}_2.sql") -RedirectStandardOutput "$ev/${name}_2.out" -RedirectStandardError "$ev/${name}_2.err"
 $overlap=$false;for($n=0;$n -lt 25;$n++){
  $condition=if($mode -eq 'blocked'){"b.wait_event_type='Lock' and a.pid=any(pg_blocking_pids(b.pid))"}else{"a.wait_event='PgSleep' and b.wait_event='PgSleep'"}
  $proof=Q $db "select json_build_object('first_pid',a.pid,'second_pid',b.pid,'first_wait',a.wait_event,'second_wait',b.wait_event,'mode','$mode') from pg_stat_activity a,pg_stat_activity b where a.datname='$db' and b.datname='$db' and a.application_name='hardening_1' and b.application_name='hardening_2' and $condition"
  if($proof){$proof|Set-Content "$ev/${name}_overlap.json";$overlap=$true;break};Start-Sleep -Milliseconds 100
 }
 if(!$p1.WaitForExit(15000) -or !$p2.WaitForExit(15000)){throw 'Worker timeout'}
 $err=(Get-Content "$ev/${name}_1.err" -Raw)+(Get-Content "$ev/${name}_2.err" -Raw)
 if(!$overlap -or $p1.ExitCode -ne 0 -or $p2.ExitCode -ne 0 -or $err -match '40P01|deadlock detected'){throw "Worker/overlap/deadlock failure $name"}
 $out=Get-Content "$ev/${name}_2.out" -Raw;if($out -notmatch [regex]::Escape($expect)){throw "Unexpected response $name"}
 if($post){Q $db $post|Out-Null}
 if((Q $db $validate) -ne 't'){throw "State invariant failure $name"}
 $results+=@{case=$name;database=$db;overlap=$mode;expected=$expect;assertions=4;failed=0}
 Write-Host "PASS ${name}: genuine $mode overlap, response, invariants, no deadlock"
}
$results|ConvertTo-Json -Depth 4|Set-Content "$ev/concurrency_results.json"
Write-Host 'PASS 14 concurrency scenarios, 56 assertions; independent sessions; all case databases retained.'


