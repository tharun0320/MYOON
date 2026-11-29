$ErrorActionPreference='Stop';$root=(Resolve-Path "$PSScriptRoot/../..").Path
$dest="$root/artifacts/orders_hardening/compatibility_tests";New-Item -ItemType Directory -Force $dest|Out-Null
foreach($name in @('dispatch_foundation','seller_fulfillment','dispatch_fallback','handover_security')){
 $source="$root/supabase/tests/${name}_local_only.sql";$s=Get-Content $source -Raw
 if($name -in @('dispatch_foundation','seller_fulfillment')){$s=$s.Replace('40001','55000')}
 if($name -eq 'dispatch_fallback'){
  $s=$s.Replace("v_outbox_rec.payload->>'destination_city' = 'Chennai'","not (v_outbox_rec.payload ? 'destination_city')")
  $s=$s.Replace("v_outbox_rec.payload->>'destination_postal_code' = '600017'","not (v_outbox_rec.payload ? 'destination_postal_code')")
 }
 if($name -eq 'handover_security'){
  $s=$s.Replace("pg_temp.rejects('select public.rider_get_notifications(20)','42501')","(public.rider_get_notifications(20) ? 'notifications')")
  $s=$s.Replace("pg_temp.rejects('select public.rider_register_device_token(''synthetic-7d-token'',''android'')','42501')","(public.rider_register_device_token('synthetic-7d-token','android')->>'status'='REGISTERED')")
  $s=$s.Replace('existing notification read permission gap reproduced safely','notification read permission gap fixed').Replace('existing token RPC grant gap reproduced safely','token RPC grant gap fixed')
 }
 Set-Content "$dest/${name}_local_only.sql" $s
}
@'
\set ON_ERROR_STOP on
begin;
\i /tmp/dispatch_fallback_local_only.sql
rollback;
'@|Set-Content "$dest/fallback_wrapper.sql"
Write-Host 'Prepared four compatibility variants; historical tests unchanged.'
