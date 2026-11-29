#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param([string[]]$ArchiveName)
. "$PSScriptRoot/Backup.Common.ps1"
if(!$ArchiveName){Get-ChildItem -LiteralPath $RecoveryRoot -Filter 'myoon-*.7z' -File|Select-Object Name,Length,LastWriteTimeUtc;return}
# Resolve and validate EVERY requested pair before the first destructive action.
$pairs=@(foreach($name in $ArchiveName){$path=Get-BackupArchive $name;@{Name=$name;Archive=$path;Sidecar=$path+'.json';Hash=(Get-FileHash -LiteralPath $path).Hash}})
if(@($ArchiveName|Sort-Object -Unique).Count -ne $ArchiveName.Count){throw 'Duplicate selection rejected'}
foreach($pair in $pairs){
 if($PSCmdlet.ShouldProcess($pair.Name,'Delete exact local archive and sidecar')){
  Confirm-Operation ('DELETE '+$pair.Name)
  # Revalidate after operator interaction; never follow a substituted link.
  $path=Get-BackupArchive $pair.Name
  if((Get-FileHash -LiteralPath $path).Hash -cne $pair.Hash){throw 'Selection changed'}
  try{Remove-Item -LiteralPath $path -ErrorAction Stop;Remove-Item -LiteralPath $pair.Sidecar -ErrorAction Stop}
  catch{throw 'Deletion partially failed; inspect this exact pair privately. No retry or broad cleanup.'}
  Write-Host ('Deleted selected local pair: '+$pair.Name)
 }
}
# No hosted access, recursive deletion, retention timer, wildcard deletion or Docker cleanup.