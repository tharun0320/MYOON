#Requires -Version 7.0
[CmdletBinding(DefaultParameterSetName='Hosted')]
param(
 [Parameter(Mandatory,ParameterSetName='Dummy')][string]$DummyBackupFile,
 [Parameter(Mandatory,ParameterSetName='Hosted')][string]$ApprovedInventoryFile,
 [Parameter(Mandatory,ParameterSetName='Hosted')][string]$ApprovedInventorySHA256,
 [Parameter(Mandatory,ParameterSetName='Hosted')][string]$PgPassFile,
 [Parameter(Mandatory,ParameterSetName='Hosted')][string]$CaCertificate)
. "$PSScriptRoot/Backup.Common.ps1"
$dummy=$PSCmdlet.ParameterSetName -eq 'Dummy'
Assert-HostSafety -DummyOnly:$dummy
if($dummy){
 Assert-PrivatePath $DummyBackupFile|Out-Null
 if((Get-FileHash -LiteralPath $DummyBackupFile).Hash -cne $DummySHA256){throw 'Only the previously verified harmless fixture is accepted'}
 Confirm-Operation 'PACKAGE VERIFIED DUMMY ONLY'
}else{
 Assert-PrivatePath $ApprovedInventoryFile|Out-Null
 if($ApprovedInventorySHA256 -notmatch '^[A-Fa-f0-9]{64}$' -or (Get-FileHash -LiteralPath $ApprovedInventoryFile).Hash -ine $ApprovedInventorySHA256){throw 'Approved inventory identity missing/mismatched'}
 $expected=Read-PrivateJson $ApprovedInventoryFile 32MB
 try{Assert-SourceInventory $expected}catch{throw 'Approved inventory invalid; private contents suppressed'}
 if($expected.Profile -cne 'HOSTED_DEV'){throw 'Hosted approval cannot use dummy inventory'}
 foreach($path in @($PgPassFile,$CaCertificate)){Assert-PrivatePath $path|Out-Null;Assert-PrivateAcl $path;if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Private credential/CA missing'}}
 if((Get-Item -LiteralPath $PgPassFile).Length -eq 0){throw 'Empty credential file'}
 Confirm-Operation "EXPORT $ProjectRef WITH APPROVED AUTH AND EXACT STORAGE SCOPE"
 Confirm-Operation 'QUIET WINDOW ACTIVE AND PC ONLY CUSTODY APPROVED'
}
$run=New-PrivateRun 'pending';$payload=Join-Path $run 'payload';New-Item -ItemType Directory -Path $payload|Out-Null
$stamp=[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ');$prefix=if($dummy){'dummy'}else{'dev'}
$archive=Assert-PrivatePath (Join-Path $RecoveryRoot "myoon-$prefix-$stamp.7z")
try{
 if($dummy){
  Copy-Item -LiteralPath $DummyBackupFile -Destination "$payload/database.dump"
  'DUMMY ONLY: no database roles or customer data exported.'|Set-Content "$payload/roles.reference.sql" -Encoding utf8
  $inventory=@{FormatVersion=2;Profile='DUMMY';Project=$ProjectRef;Metadata=@{SourceSHA256=$DummySHA256};TableData=@{};Storage=@()}
 }else{
  $connection=@{PGHOST="db.$ProjectRef.supabase.co";PGPORT='5432';PGUSER='postgres';PGDATABASE='postgres';PGPASSFILE=(Resolve-Path -LiteralPath $PgPassFile).Path;PGSSLMODE='verify-full';PGSSLROOTCERT=(Resolve-Path -LiteralPath $CaCertificate).Path;PGCONNECT_TIMEOUT='15';PGOPTIONS='-c default_transaction_read_only=on'}
  $inventory=Get-SourceInventory $connection $run 'before'
  [long]$estimated=0;foreach($stat in $inventory.TableData.Values){$estimated+=[long]$stat.Bytes}
  if(([IO.DriveInfo]::new([IO.Path]::GetPathRoot($RecoveryRoot))).AvailableFreeSpace -lt ([Math]::Max(5GB,8*$estimated+2GB))){throw 'Insufficient staging/encryption/decryption headroom'}
  if((Get-CanonicalHash $inventory.Metadata) -cne (Get-CanonicalHash $expected.Metadata) -or (Get-CanonicalHash @($inventory.Storage)) -cne (Get-CanonicalHash @($expected.Storage))){throw 'Source config or exact Storage scope differs from reviewed contract'}
  $permitted=@('address_private','auth','cart_private','extensions','graphql','graphql_public','public','realtime','storage','supabase_migrations','vault')
  if((@($inventory.Metadata.Schemas|Sort-Object) -join '|') -cne (@($permitted|Sort-Object) -join '|')){throw 'Unknown schema scope; no silent expansion'}
  $schemas=@($permitted|ForEach-Object {'--schema='+$_})
  Invoke-PrivateTool "$PgBin/pg_dumpall.exe" @('-w','--roles-only','--no-role-passwords','--quote-all-identifiers','--file',"$payload/roles.reference.sql") "$run/roles.log" -Environment $connection -ClearPgEnvironment
  # One raw logical archive includes schema, data, Auth dependencies and history together.
  Invoke-PrivateTool "$PgBin/pg_dump.exe" ($schemas+@('-w','--format=custom','--strict-names','--lock-wait-timeout=10000','--file',"$payload/database.dump")) "$run/database.log" -Environment $connection -ClearPgEnvironment -TimeoutSeconds 900
  if($inventory.Storage.Count){New-Item -ItemType Directory -Path "$payload/storage"|Out-Null}
  $cli=if($inventory.Storage.Count){Resolve-SupabaseCli}else{$null}
  if(@(Get-ChildItem Env:|Where-Object {$_.Name -like 'SUPABASE_*' -and $_.Name -ne 'SUPABASE_ACCESS_TOKEN'}).Count){throw 'Unexpected Supabase CLI environment override'}
  if($inventory.Storage.Count -and (Get-FileHash -LiteralPath $cli).Hash -cne $SupabaseCliSha256){throw 'Storage tool changed'}
  foreach($object in $inventory.Storage){
   Invoke-PrivateTool $cli @('storage','cp',"--remote=$ProjectRef",("ss:///"+$object.Bucket+'/'+$object.Key),(Join-Path $payload $object.LocalPath),'--workdir',$run,'--log-level','error') (Join-Path $run ((Split-Path $object.LocalPath -Leaf)+'.log')) -TimeoutSeconds 180
   if((Get-Item -LiteralPath (Join-Path $payload $object.LocalPath)).Length -ne $object.Bytes){throw 'Storage object size mismatch'}
  }
  $after=Get-SourceInventory $connection $run 'after'
  if((Get-CanonicalHash $inventory) -cne (Get-CanonicalHash $after)){throw 'Source changed within quiet window; package incomplete'}
 }
 $inventory|ConvertTo-Json -Depth 100|Set-Content "$payload/inventory.json" -Encoding utf8
 ConvertTo-Json -InputObject @($inventory.Storage) -Depth 20|Set-Content "$payload/storage-index.json" -Encoding utf8
 Invoke-PrivateTool "$PgBin/pg_restore.exe" @('--file','NUL',"$payload/database.dump") "$run/decode.log"
 $toc=Invoke-PrivateTool "$PgBin/pg_restore.exe" @('--list',"$payload/database.dump") "$run/toc.log" -ReturnOutput
 Assert-DumpCoverage $toc $inventory (Get-Content -LiteralPath "$payload/roles.reference.sql" -Raw)
 $toolResults=@(Get-ChildItem -LiteralPath $run -Filter '*.log' -File|ForEach-Object {Read-PrivateJson $_.FullName})
 ConvertTo-Json -InputObject $toolResults -Depth 6|Set-Content "$payload/tool-results.json" -Encoding utf8
 $manifest=@{FormatVersion=2;Profile=$inventory.Profile;Project=$ProjectRef;CreatedUtc=[DateTime]::UtcNow.ToString('o');Files=@(Get-PayloadManifest $payload)}
 Assert-Manifest $manifest
 $manifest|ConvertTo-Json -Depth 20|Set-Content "$payload/manifest.json" -Encoding utf8
 Assert-Payload $payload $manifest
 if(Test-Path -LiteralPath $archive){throw 'Refuse archive overwrite'}
 Write-Host 'Choose a separate strong archive password in the hidden 7-Zip prompts (twice). Passwords are never script arguments.'
 # Only creation uses bare -p. Read operations OMIT -p to trigger hidden prompts.
 Invoke-PrivateTool $SevenZip @('a','-t7z','-mhe=on','-p',$archive,(Join-Path $payload '*')) "$run/encryption.log" -Interactive -TimeoutSeconds 600
 $record=@{FormatVersion=2;Archive=(Split-Path $archive -Leaf);Profile=$inventory.Profile;CreatedUtc=[DateTime]::UtcNow.ToString('o');Bytes=(Get-Item -LiteralPath $archive).Length;SHA256=(Get-FileHash -LiteralPath $archive).Hash;Status='ENCRYPTED_UNVERIFIED';Restore='NOT_TESTED'}
 $record|ConvertTo-Json|Set-Content -LiteralPath ($archive+'.json') -Encoding utf8
 Write-Host ('Created '+$record.Archive+'; run Test-MyoonBackup.ps1 next. Private plaintext staging is retained.')
}catch{
 @{Status='INCOMPLETE';Utc=[DateTime]::UtcNow.ToString('o');Reason='Stopped safely; raw errors suppressed; inspect prerequisites privately'}|ConvertTo-Json|Set-Content "$run/status.json" -Encoding utf8
 throw 'Backup incomplete. No automatic cleanup or retry; private partial files retained.'
}
