$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path;$ev="$root/artifacts/orders_delivery_completion"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count){throw 'Docker overrides prohibited'}
if((docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Not local Docker'}
$c=(Get-Content "$ev/container.txt").Trim();$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($c -notmatch '^myoon-delivery-completion-[0-9]+$' -or $i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none' -or @($i.Mounts|Where-Object Type -in @('bind','volume')).Count -or @($i.HostConfig.PortBindings.PSObject.Properties).Count){throw 'Isolation failed'}
function Q([string]$db,[string]$sql){$r=& docker --context desktop-linux exec $c psql -h /var/run/postgresql -U supabase_admin -d $db -At -v ON_ERROR_STOP=1 -c $sql 2>&1;if($LASTEXITCODE){throw ($r -join "`n")};return ($r -join "`n").Trim()}
function FileSql([string]$db,[string]$sql,[string]$name){
 $p="$ev/$name.sql";Set-Content $p $sql
 & docker --context desktop-linux cp $p "${c}:/tmp/$name.sql" *> $null;if($LASTEXITCODE){throw 'SQL copy failed'}
 & docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $db -v ON_ERROR_STOP=1 -f "/tmp/$name.sql" *> "$ev/$name.log"
 if($LASTEXITCODE){throw "SQL failed: $name"}
}
$o='f1000001-0000-0000-0000-000000000001';$a='d1000000-0000-0000-0000-000000000001';$u='a0000000-0000-0000-0000-000000000001';$seller='c0000000-0000-0000-0000-000000000001'
$req='ce000000-0000-0000-0000-000000000001';$req2='ce000000-0000-0000-0000-000000000002'
function Auth([string]$uid,[string]$body){return "set local role authenticated;select set_config('request.jwt.claim.sub','$uid',true);$body"}
function Body([string]$kind){switch($kind){
 'complete' {return (Auth $a "select delivery_test.complete('$req',false);")}
 'newrequest' {return (Auth $a "select delivery_test.complete('$req2',false);")}
 'wrong' {return (Auth $a "select delivery_test.complete('$req',true);")}
 'denied_rider' {return (Auth $a "do `$`$ begin perform delivery_test.complete('$req',false);raise exception 'unexpected authorization';exception when insufficient_privilege then raise notice 'EXPECTED_42501';end `$`$;")}
 'admin_revoke' {return (Auth $u "select public.order_revoke_delivery((select id from public.delivery_assignments where order_id='$o' and status in ('assigned','completed')),'synthetic incident');")}
 'force_revoke' {return "select 1 from public.orders where id='$o' for update;update public.delivery_assignments set status='revoked' where order_id='$o' and status='assigned';"}
 'payment_void' {return "select 1 from public.orders where id='$o' for update;update public.order_payments set payment_status='voided' where order_id='$o' and payment_status='pending_collection';"}
 'payment_cas' {return "select 1 from public.orders where id='$o' for update;with changed as(update public.order_payments set payment_status='voided' where order_id='$o' and payment_status='pending_collection' returning id) select case when count(*)=0 then 'NOT_PENDING' else 'CHANGED' end from changed;"}
 'lock' {return "select 1 from public.orders where id='$o' for update;"}
 default {throw 'Unknown action'}
}}
$cases=@(
 @{Name='same_request';First='complete';Second='complete';Want='COMPLETED';Receipts=1;State='delivered';Payment='collected'},
 @{Name='different_request';First='complete';Second='newrequest';Want='ORDER_ALREADY_DELIVERED';Receipts=1;State='delivered';Payment='collected'},
 @{Name='complete_then_revoke';First='complete';Second='admin_revoke';Want='ASSIGNMENT_NOT_RELEASABLE';Receipts=1;State='delivered';Payment='collected'},
 @{Name='revoke_denied_then_complete';First='admin_revoke';Second='complete';Want='COMPLETED';Receipts=1;State='delivered';Payment='collected'},
 @{Name='forced_revoke_then_complete';First='force_revoke';Second='denied_rider';Want='EXPECTED_42501';Receipts=0;State='out_for_delivery';Payment='pending_collection'},
 @{Name='payment_change_then_complete';First='payment_void';Second='complete';Want='PAYMENT_STATE_INVALID';Receipts=0;State='out_for_delivery';Payment='voided'},
 @{Name='complete_then_payment_cas';First='complete';Second='payment_cas';Want='NOT_PENDING';Receipts=1;State='delivered';Payment='collected'},
 @{Name='code_expires_during_wait';First='lock';Second='complete';Want='VERIFICATION_EXPIRED';Receipts=0;State='out_for_delivery';Payment='pending_collection'},
 @{Name='last_failed_attempt';First='wrong';Second='complete';Want='ATTEMPTS_EXHAUSTED';Receipts=0;State='out_for_delivery';Payment='pending_collection'},
 @{Name='rollback_then_retry';First='complete';Second='complete';Want='COMPLETED';Receipts=1;State='delivered';Payment='collected';Rollback=$true}
)
$results=@();$docker=(Get-Command docker).Source
foreach($case in $cases){
 $space=& docker --context desktop-linux exec $c df -Pm /var/lib/postgresql/data
 if($LASTEXITCODE -or [int](($space[-1] -split '\s+')[3]) -lt 64){throw 'Insufficient local clone space; no cleanup attempted'}
 $db='complete_'+$case.Name+'_'+(Get-Date -Format HHmmssfff)
 if((Q template1 "select count(*) from pg_stat_activity where datname='postgres' and backend_type not in ('pg_cron launcher','pg_net 0.20.4 worker')") -ne '0'){throw 'Unexpected source session'}
 try{
  Q template1 'alter database postgres allow_connections false'|Out-Null
  Q template1 "select pg_terminate_backend(pid) from pg_stat_activity where datname='postgres'"|Out-Null
  & docker --context desktop-linux exec $c createdb -h /var/run/postgresql -U postgres --maintenance-db=template1 -T postgres $db
  if($LASTEXITCODE){throw 'Clone failed'}
 }finally{Q template1 'alter database postgres allow_connections true'|Out-Null}
 $setup=@'
\set ON_ERROR_STOP on
begin;
create schema delivery_test;
revoke all on schema delivery_test from public;
create table delivery_test.inputs(order_id uuid,code text);
revoke all on delivery_test.inputs from public,anon,authenticated;
-- This fixture-only helper keeps synthetic codes out of worker SQL/output. Never deploy.
create function delivery_test.complete(req uuid,wrong boolean) returns jsonb language plpgsql security definer set search_path='' as $$
declare i delivery_test.inputs%rowtype;begin
 select * into i from delivery_test.inputs;
 return public.order_complete_cod_delivery(i.order_id,case when wrong then case when i.code='00000000' then '00000001' else '00000000' end else i.code end,205000,true,req);
end $$;
revoke all on function delivery_test.complete(uuid,boolean) from public;
grant usage on schema delivery_test to authenticated;
grant execute on function delivery_test.complete(uuid,boolean) to authenticated;
do $$ declare o uuid:='f1000001-0000-0000-0000-000000000001';f uuid;aid uuid;r jsonb;begin
 update public.rider_presence set last_seen_at=clock_timestamp();
 insert into public.admin_users(user_id,role,is_active) values('a0000000-0000-0000-0000-000000000001','support_admin',true);
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 perform public.order_dispatch_create_wave(o,1);
 select id into f from public.delivery_offers where order_id=o and partner_id='d1000000-0000-0000-0000-000000000001';
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 r:=public.order_claim_delivery(f);aid:=(r->>'assignment_id')::uuid;
 perform set_config('request.jwt.claim.sub','c0000000-0000-0000-0000-000000000001',true);
 r:=public.order_acknowledge_handover(o,aid,gen_random_uuid());
 perform set_config('request.jwt.claim.sub','d1000000-0000-0000-0000-000000000001',true);
 perform public.rider_confirm_handover((r->>'handover_id')::uuid);
 perform set_config('request.jwt.claim.sub','a0000000-0000-0000-0000-000000000001',true);
 r:=public.order_create_delivery_code(o,gen_random_uuid());
 insert into delivery_test.inputs values(o,r->>'delivery_code');
 perform public.order_acknowledge_cod_tendered(o,true,gen_random_uuid());
end $$;
commit;
'@
 FileSql $db $setup "$($case.Name)_setup"
 if($case.Name -eq 'code_expires_during_wait'){Q $db "update orders_private.delivery_confirmation_credentials set issued_at=clock_timestamp()-interval '1 second',expires_at=clock_timestamp()+interval '2 seconds' where order_id='$o'"|Out-Null}
 if($case.Name -eq 'last_failed_attempt'){Q $db "update orders_private.delivery_confirmation_credentials set attempts=4 where order_id='$o';update orders_private.delivery_verification_guards set failed_attempts=4 where order_id='$o'"|Out-Null}
 foreach($worker in 1,2){
  $body=if($worker -eq 1){Body $case.First}else{Body $case.Second};$pause=if($worker -eq 1){'select pg_sleep(4);'}else{''}
  $ending=if($worker -eq 1 -and $case.Rollback){'rollback;'}else{'commit;'}
  $sql="\set ON_ERROR_STOP on`nbegin;set local statement_timeout='12s';set application_name='completion_$worker';$body $pause $ending"
  Set-Content "$ev/$($case.Name)_$worker.sql" $sql
  & docker --context desktop-linux cp "$ev/$($case.Name)_$worker.sql" "${c}:/tmp/$($case.Name)_$worker.sql" *> $null
  if($LASTEXITCODE){throw 'Worker copy failed'}
 }
 $p1=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/$($case.Name)_1.sql") -RedirectStandardOutput "$ev/$($case.Name)_1.out" -RedirectStandardError "$ev/$($case.Name)_1.err"
 $sleeping=$false
 for($n=0;$n -lt 30;$n++){if((Q $db "select count(*) from pg_stat_activity where datname='$db' and application_name='completion_1' and wait_event='PgSleep'") -eq '1'){$sleeping=$true;break};Start-Sleep -Milliseconds 100}
 if(!$sleeping){throw "First worker did not reach lock-holding sleep: $($case.Name)"}
 $p2=Start-Process $docker -WindowStyle Hidden -PassThru -ArgumentList @('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$db,'-f',"/tmp/$($case.Name)_2.sql") -RedirectStandardOutput "$ev/$($case.Name)_2.out" -RedirectStandardError "$ev/$($case.Name)_2.err"
 $overlap=$false
 for($n=0;$n -lt 25;$n++){
  $proof=Q $db "select json_build_object('blocked_pid',b.pid,'blocker_pid',a.pid,'wait',b.wait_event_type) from pg_stat_activity b join pg_stat_activity a on a.pid=any(pg_blocking_pids(b.pid)) where b.datname='$db' and b.application_name='completion_2' and a.application_name='completion_1' and b.wait_event_type='Lock'"
  if($proof){$proof|Set-Content "$ev/$($case.Name)_overlap.json";$overlap=$true;break};Start-Sleep -Milliseconds 100
 }
 if(!$p1.WaitForExit(15000) -or !$p2.WaitForExit(15000)){throw 'Worker timeout'}
 if(!$overlap -or $p1.ExitCode -ne 0 -or $p2.ExitCode -ne 0){throw "Overlap/worker failed: $($case.Name)"}
 $out=(Get-Content "$ev/$($case.Name)_2.out" -Raw)+(Get-Content "$ev/$($case.Name)_2.err" -Raw)
 if($out -notmatch [regex]::Escape($case.Want)){throw "Unexpected second response: $($case.Name)"}
 if($case.Name -eq 'same_request'){
  $first=Get-Content "$ev/$($case.Name)_1.out" -Raw
  $one=[regex]::Match($first,'"receipt_id":\s*"([^"]+)"').Groups[1].Value
  if(!$one -or $out -notmatch [regex]::Escape($one)){throw 'Concurrent retry did not return original receipt'}
 }
 if((Q $db "select count(*) from orders_private.cod_collection_receipts where order_id='$o'") -ne [string]$case.Receipts){throw 'Receipt count mismatch'}
 $integrity=Q $db "select (select order_status='$($case.State)' from public.orders where id='$o') and (select count(*)=$($case.Receipts) from public.order_status_events where order_id='$o' and to_status='delivered') and (select payment_status='$($case.Payment)' and amount_paise=205000 from public.order_payments where order_id='$o') and not exists(select 1 from orders_private.cod_collection_receipts group by order_id having count(*)>1)"
 if($integrity -ne 't'){throw 'Atomic receipt/status/payment integrity failed'}
 $results+=@{case=$case.Name;overlap=$true;response=$case.Want;assertions=4;failed=0;database=$db}
 Write-Host "PASS $($case.Name): overlap + response + receipt count + integrity"
}
$results|ConvertTo-Json -Depth 4|Set-Content "$ev/concurrency_results.json"
Write-Host 'PASS 10 overlapping-session cases, 40 assertions; all local data retained.'
