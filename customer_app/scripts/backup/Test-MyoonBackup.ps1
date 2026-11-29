#Requires -Version 7.0
[CmdletBinding()]
param([Parameter(Mandatory)][string]$ArchiveName,[switch]$RestoreLocal,
 [string]$ReviewedRolesFile,[string]$ReviewedRolesSHA256,
 [string]$ResumeDummyVerificationDirectory,[switch]$DummyRestoreApproved,[string]$ResumeDummyContainerName)
. "$PSScriptRoot/Backup.Common.ps1"
$archive=Get-BackupArchive $ArchiveName
$record=Read-PrivateJson ($archive+'.json')
$dummy=$record.Profile -eq 'DUMMY'
Assert-HostSafety -DummyOnly:$dummy
if(($ResumeDummyVerificationDirectory -or $DummyRestoreApproved -or $ResumeDummyContainerName) -and (!$dummy -or !$RestoreLocal)){throw 'Dummy resume flags cannot bypass hosted verification'}
if($ResumeDummyVerificationDirectory){
 if($record.Status -cne 'DECRYPT_HASH_VERIFIED'){throw 'No prior verified decryption'}
 $run=Assert-PrivatePath $ResumeDummyVerificationDirectory;Assert-PrivateAcl $run
 if((Split-Path $run -Leaf) -notmatch '^verification-[0-9TZ]+$'){throw 'Not a verification directory'}
}else{Confirm-Operation "DECRYPT $ArchiveName";$run=New-PrivateRun 'verification'}
try{
 if(!$ResumeDummyVerificationDirectory){
 # Inspect every entry before extracting even the manifest.
 $entries=Get-ArchiveEntries $archive "$run/list.log"
 Write-Host 'Enter the SAME password privately to inspect the bounded manifest in memory.'
 $json=Invoke-PrivateTool $SevenZip @('e','-so','-bso0','-bsp0','-sccUTF-8',$archive,'manifest.json') "$run/manifest-read.log" -Interactive -ReturnOutput
 $manifest=ConvertFrom-Json -InputObject $json -AsHashtable -Depth 100
 Assert-Manifest $manifest
 if($manifest.Profile -cne $record.Profile){throw 'Sidecar/package profile mismatch'}
 $expected=@($manifest.Files)+@(@{Path='manifest.json';Bytes=([Text.Encoding]::UTF8.GetByteCount($json))})
 $actual=@($entries|Where-Object {$_.Folder -ne '+'})
 if($actual.Count -ne $expected.Count){throw 'Archive file coverage mismatch'}
 foreach($entry in $actual){
  $match=@($expected|Where-Object {$_.Path -ceq $entry.Path})
  if($match.Count -ne 1 -or [long]$entry.Size -ne $match[0].Bytes -or $entry.Encrypted -ne '+' -or $entry.Method -notmatch '7zAES'){throw 'Archive entry size/encryption mismatch'}
 }
 $payload=Join-Path $run 'payload'
 Write-Host 'Entry and manifest checks passed. Enter the SAME password for extraction.'
 Invoke-PrivateTool $SevenZip @('x','-bso0','-bsp0',"-o$payload",$archive) "$run/extract.log" -Interactive
 Assert-Payload $payload $manifest
 }else{
  # Resumption is restricted to the fixed, immutable, previously verified dummy dump.
  $payload=Join-Path $run 'payload';$manifest=Read-PrivateJson "$payload/manifest.json"
  if($manifest.Profile -cne 'DUMMY'){throw 'Only dummy plaintext may resume'}
  Assert-Payload $payload $manifest
 }
 # Ensure the encrypted original did not change during inspection/extraction.
 if((Get-FileHash -LiteralPath $archive).Hash -cne $record.SHA256){throw 'Archive changed during verification'}
 Invoke-PrivateTool "$PgBin/pg_restore.exe" @('--file','NUL',"$payload/database.dump") "$run/decode.log"
 $inventory=Read-PrivateJson "$payload/inventory.json" 32MB
 $toc=Invoke-PrivateTool "$PgBin/pg_restore.exe" @('--list',"$payload/database.dump") "$run/toc.log" -ReturnOutput
 Assert-DumpCoverage $toc $inventory (Get-Content -LiteralPath "$payload/roles.reference.sql" -Raw)
 $record.Status='DECRYPT_HASH_VERIFIED'
 $record|ConvertTo-Json|Set-Content -LiteralPath ($archive+'.json') -Encoding utf8
 if(!$RestoreLocal){Write-Host 'PASS: exact encrypted payload, decryption and hashes verified. Restore not tested.';return}
 $docker=Assert-LocalDocker
 Assert-DockerStorage -DummyOnly:$dummy
 if(!$dummy){
  Assert-PrivatePath $ReviewedRolesFile|Out-Null;Assert-PrivateAcl $ReviewedRolesFile
  if($ReviewedRolesSHA256 -notmatch '^[A-Fa-f0-9]{64}$' -or (Get-FileHash -LiteralPath $ReviewedRolesFile).Hash -ine $ReviewedRolesSHA256){throw 'Reviewed local roles SQL approval/hash required'}
  Confirm-Operation 'RESTORE AUTH CUSTOMER DATA INTO A NEW ISOLATED LOCAL TARGET'
  Copy-Item -LiteralPath $ReviewedRolesFile -Destination "$run/roles.reviewed.sql"
 }elseif(!$DummyRestoreApproved){Confirm-Operation 'RESTORE VERIFIED DUMMY ONLY'}
 if($ResumeDummyContainerName){
  $targetRecord=Read-PrivateJson "$run/target.json"
  if(!$ResumeDummyVerificationDirectory -or $ResumeDummyContainerName -notmatch '^myoon-hardened-recovery-[0-9]{21}$' -or $targetRecord.Container -cne $ResumeDummyContainerName -or $targetRecord.Image -cne $LocalImage){throw 'Not this dummy run target'}
  $container=$ResumeDummyContainerName
 }else{$container='myoon-hardened-recovery-'+[DateTime]::UtcNow.ToString('yyyyMMddHHmmssfffffff')}
 $names=(Invoke-PrivateTool $docker @('--context','desktop-linux','ps','-a','--format','{{.Names}}') "$run/names.log" -ReturnOutput) -split '\r?\n'
 if(!$ResumeDummyContainerName -and $container -in $names){throw 'Target already exists'}
 # tmpfs contains only the new target. It never mounts the persistent MYOON volume.
 if(!$ResumeDummyContainerName){
  Invoke-PrivateTool $docker @('--context','desktop-linux','run','-d','--pull','never','--name',$container,'--network','none','--tmpfs','/var/lib/postgresql/data:rw,nosuid,size=1g','-e','POSTGRES_HOST_AUTH_METHOD=trust','--mount',"type=bind,source=$run,target=/recovery,readonly",$LocalImage,'postgres','-D','/etc/postgresql','-c','listen_addresses=','-c','unix_socket_directories=/var/run/postgresql') "$run/create.log"
  @{Container=$container;Image=$LocalImage;Utc=[DateTime]::UtcNow.ToString('o')}|ConvertTo-Json|Set-Content "$run/target.json" -Encoding utf8
 }
 $targetJson=Invoke-PrivateTool $docker @('--context','desktop-linux','inspect',$container) "$run/inspect.log" -ReturnOutput
 $target=($targetJson|ConvertFrom-Json)[0]
 if($target.Image -cne $LocalImage -or $target.HostConfig.NetworkMode -cne 'none' -or @($target.HostConfig.PortBindings.PSObject.Properties).Count -or @($target.Mounts|Where-Object {$_.Type -eq 'volume'}).Count -or $target.HostConfig.Tmpfs.'/var/lib/postgresql/data' -notmatch 'size=1g' -or @($target.Mounts|Where-Object {$_.Type -eq 'bind' -and ($_.Destination -ne '/recovery' -or $_.RW)}).Count){throw 'Actual target isolation rejected'}
 $mount=@($target.Mounts|Where-Object {$_.Type -eq 'bind' -and $_.Destination -eq '/recovery'})
 if($mount.Count -ne 1 -or [IO.Path]::GetFullPath($mount[0].Source) -ine [IO.Path]::GetFullPath($run)){throw 'Actual backup mount source rejected'}
 $ready=$false
 for($i=0;$i -lt 30;$i++){
  try{Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'pg_isready','-h','/var/run/postgresql','-U','supabase_admin','-d','postgres') "$run/readiness.log" -TimeoutSeconds 3;$ready=$true;break}catch{Start-Sleep -Milliseconds 500}
 }
 if(!$ready){throw 'Target startup timed out; retained for review'}
 if(!$dummy){
  # Fresh database only; never reset/adopt an existing database.
  Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'createdb','-U','supabase_admin','--template=template0','myoon_recovery') "$run/database.log"
  Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'psql','-X','-U','supabase_admin','-d','myoon_recovery','-v','ON_ERROR_STOP=1','-c','DROP SCHEMA public;') "$run/empty-schema.log"
  Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'psql','-X','-U','supabase_admin','-d','myoon_recovery','-v','ON_ERROR_STOP=1','-1','-f','/recovery/roles.reviewed.sql') "$run/roles.log"
  $db='myoon_recovery'
 }else{$db='postgres'}
 Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'pg_restore','-h','/var/run/postgresql','-U','supabase_admin','-d',$db,'--exit-on-error','--single-transaction','/recovery/payload/database.dump') "$run/restore.log" -TimeoutSeconds 600
 if($dummy){
  $check=Invoke-PrivateTool $docker @('--context','desktop-linux','exec',$container,'psql','-X','-h','/var/run/postgresql','-U','supabase_admin','-d','postgres','-At','-v','ON_ERROR_STOP=1','-c',"BEGIN READ ONLY; SELECT count(*)=1 AND bool_and(id=1 AND note='harmless local persistence test') FROM myoon_local_smoke.persistence_probe; SELECT string_agg(attname||':'||format_type(atttypid,atttypmod)||':'||attnotnull,',' ORDER BY attnum) FROM pg_attribute WHERE attrelid='myoon_local_smoke.persistence_probe'::regclass AND attnum>0 AND NOT attisdropped; SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conrelid='myoon_local_smoke.persistence_probe'::regclass; COMMIT;") "$run/acceptance.log" -ReturnOutput
  if($check -notmatch '(?m)^t\r?$' -or $check -notmatch 'id:integer:true,note:text:true' -or $check -notmatch 'PRIMARY KEY \(id\)'){throw 'Dummy recovery acceptance mismatch'}
  $record.Restore='DUMMY_DATA_AND_STRUCTURE_VERIFIED'
 }else{$record.Restore='SQL_REPLAY_ONLY_ACCEPTANCE_PENDING'}
 $record|ConvertTo-Json|Set-Content -LiteralPath ($archive+'.json') -Encoding utf8
 @{Status='PASS';Profile=$record.Profile;Container=$container;Utc=[DateTime]::UtcNow.ToString('o');Result=$record.Restore}|ConvertTo-Json|Set-Content "$run/result.json" -Encoding utf8
 Write-Host "PASS: $($record.Restore). New target $container retained. No automatic cleanup."
}catch{
 @{Status='INCOMPLETE';Utc=[DateTime]::UtcNow.ToString('o');Reason='Stopped safely; no raw error/credential logging'}|ConvertTo-Json|Set-Content "$run/status.json" -Encoding utf8
 throw 'Verification stopped safely; private partial files/target retained. No cleanup or retry performed.'
}
