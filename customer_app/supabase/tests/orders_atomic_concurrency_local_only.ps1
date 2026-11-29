param([switch]$Retry,[switch]$SameFirst,[ValidateSet('postgres','myoon_atomic_race_verify')][string]$Database='postgres')
$ErrorActionPreference='Stop'
$root=(Resolve-Path "$PSScriptRoot/../..").Path;$ev="$root/artifacts/orders_atomic"
if(@(Get-ChildItem Env:|Where-Object Name -Match '^(DOCKER|COMPOSE)_').Count -or (docker context show).Trim() -ne 'desktop-linux' -or (docker context inspect desktop-linux --format '{{.Endpoints.docker.Host}}').Trim() -ne 'npipe:////./pipe/dockerDesktopLinuxEngine'){throw 'Nonlocal context or override'}
$c=(Get-Content "$ev/container.txt").Trim();$i=(docker --context desktop-linux inspect $c|ConvertFrom-Json)[0]
if($i.Id -ne (Get-Content "$ev/container_id.txt").Trim() -or $i.HostConfig.NetworkMode -ne 'none'){throw 'Wrong isolated target'}
function Scalar($sql){$r=docker --context desktop-linux exec $c psql -h /var/run/postgresql -U postgres -d $Database -At -v ON_ERROR_STOP=1 -c $sql;if($LASTEXITCODE){throw 'SQL failed'};return ($r -join "`n").Trim()}
$wave=if($SameFirst){'samefirst'}elseif($Retry){'retry'}else{'lastunit'}
foreach($actor in @('A','B')){
 $user=if($SameFirst){'00000000-0000-0000-0000-00000000ad78'}elseif($actor -eq 'A' -or $Retry){'00000000-0000-0000-0000-00000000ad77'}else{'00000000-0000-0000-0000-00000000ad78'}
 $sleep=if($actor -eq 'A'){3}else{0}
 $sql=@'
\set ON_ERROR_STOP on
begin;
set application_name='myoon-atomic-$actor';
set local role authenticated;
select set_config('request.jwt.claim.sub','$user',true);
do \$\$declare w record; r jsonb;begin
 select * into w from atomic_test.work where user_id=auth.uid();
 begin
 r:=public.order_create_cod(w.qid,w.request_id);
 if r->>'status' is distinct from 'ORDER_CREATED' or (r->>'order_id')::uuid is distinct from (select id from public.orders where user_id=auth.uid() and request_id=w.request_id) then raise exception 'Unexpected order reply';end if;
 raise notice 'ORDER_CREATED';
 exception when invalid_parameter_value then raise notice 'REJECTED';end;
end\$\$;
select pg_sleep($sleep);
commit;
'@
 $sql=$sql.Replace('$actor',$actor).Replace('$user',$user).Replace('$sleep',[string]$sleep)
 # Literal SQL dollar quoting without shell interpolation.
 $sql=$sql.Replace('\$\$','$$')
 $file="$ev/$wave-$actor.sql";Set-Content $file $sql
 docker --context desktop-linux cp $file "${c}:/tmp/worker-$actor.sql" *> $null
}
$docker=(Get-Command docker).Source
$argsA=@('--context','desktop-linux','exec',$c,'psql','-h','/var/run/postgresql','-U','postgres','-d',$Database,'-v','ON_ERROR_STOP=1','-f','/tmp/worker-A.sql')
$a=Start-Process $docker -ArgumentList $argsA -WindowStyle Hidden -PassThru -RedirectStandardOutput "$ev/$wave-A.out" -RedirectStandardError "$ev/$wave-A.err"
$deadline=(Get-Date).AddSeconds(15)
do{Start-Sleep -Milliseconds 100;$sleeping=Scalar "select count(*) from pg_stat_activity where application_name='myoon-atomic-A' and wait_event='PgSleep'"}while($sleeping -ne '1' -and (Get-Date) -lt $deadline)
if($sleeping -ne '1'){throw 'A did not reach held transaction; inspect worker logs'}
$b=Start-Process $docker -ArgumentList ($argsA[0..($argsA.Length-2)]+@('/tmp/worker-B.sql')) -WindowStyle Hidden -PassThru -RedirectStandardOutput "$ev/$wave-B.out" -RedirectStandardError "$ev/$wave-B.err"
$overlap=$false
for($n=0;$n -lt 20;$n++){
 $blocked=Scalar "select count(*) from pg_stat_activity b where b.application_name='myoon-atomic-B' and b.wait_event_type='Lock' and exists(select 1 from pg_stat_activity a where a.application_name='myoon-atomic-A' and a.pid=any(pg_blocking_pids(b.pid)))"
 if($blocked -eq '1'){$overlap=$true;break};Start-Sleep -Milliseconds 100
}
if(-not $a.WaitForExit(15000) -or -not $b.WaitForExit(15000)){throw 'Worker timeout; retained for diagnostics'}
if($a.ExitCode -ne 0 -or $b.ExitCode -ne 0){throw 'Worker SQL failure'}
if(-not $overlap){throw 'Genuine blocking overlap not observed'}
"PASS: $Database $wave A/B overlap: pg_blocking_pids proved B blocked by A while A held transaction" | Tee-Object -FilePath "$ev/concurrency.log" -Append
$expected=if($SameFirst){2}else{1}; $remaining=if($SameFirst){0}else{1}
$ok=Scalar "select (select count(*) from public.orders)=$expected and (select count(*) from public.order_items)=$expected and (select count(*) from public.order_payments)=$expected and (select count(*) from public.order_status_events)=$expected and (select stock_quantity from public.product_offers where id='gate-c-010-offer')=0 and (select count(*) from public.cart_lines where user_id='00000000-0000-0000-0000-00000000ad78')=$remaining"
if($ok -ne 't'){throw 'Concurrency preservation assertion failed'}
"PASS: $Database $wave correct order/item/payment/event counts, zero stock, scoped cart result" | Tee-Object -FilePath "$ev/concurrency.log" -Append
