param(
  [Parameter(Mandatory)][string]$PairEndpoint,
  [string]$AdbPath,
  [string]$ResultPath
)
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
if(-not $AdbPath){$AdbPath=(Get-Content (Join-Path $repo 'artifacts/gate_c_portable_adb_path.txt') -Raw).Trim()}
if(-not $ResultPath){$ResultPath=Join-Path $repo 'artifacts/gate_c_wireless_pairing_manual_result.json'}
if($PairEndpoint -notmatch '^(\d{1,3}(?:\.\d{1,3}){3}):(\d{4,5})$'){
  throw 'Only a private Wi-Fi IPv4 pairing endpoint is accepted'
}
$ip=[Net.IPAddress]::Parse($Matches[1]);$port=[int]$Matches[2];$bytes=$ip.GetAddressBytes()
if(-not($bytes[0] -eq 10 -or ($bytes[0] -eq 192 -and $bytes[1] -eq 168) -or
  ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31)) -or $port -gt 65535){
  throw 'Refuse a non-private or invalid pairing endpoint'
}
$Host.UI.RawUI.WindowTitle='MYOON - Private Phone Pairing'
Write-Host 'Keep Pair device with pairing code open on your phone.'
Write-Host 'Enter ONLY its six-digit pairing code below. This is NOT a Google password.'
Write-Host 'Input is hidden. The code is not placed in arguments or saved.'
$secret=Read-Host 'Phone pairing code' -AsSecureString
$bstr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
$process=$null
try{
  $code=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
  if($code -notmatch '^\d{6}$'){throw 'Expected exactly six digits; no value was logged'}
  $start=[Diagnostics.ProcessStartInfo]::new()
  $start.FileName=$AdbPath
  $start.Arguments='pair '+$PairEndpoint
  $start.UseShellExecute=$false
  $start.CreateNoWindow=$true
  $start.RedirectStandardInput=$true
  $start.RedirectStandardOutput=$true
  $start.RedirectStandardError=$true
  $process=[Diagnostics.Process]::Start($start)
  $out=$process.StandardOutput.ReadToEndAsync();$err=$process.StandardError.ReadToEndAsync()
  $process.StandardInput.WriteLine($code);$process.StandardInput.Close();$code=$null
  if(-not $process.WaitForExit(25000)){$process.Kill();throw 'Pairing timed out; no app data changed'}
  $stdout=$out.GetAwaiter().GetResult();$stderr=$err.GetAwaiter().GetResult()
  $paired=$process.ExitCode -eq 0 -and $stdout -match 'Successfully paired'
  [pscustomobject]@{Paired=$paired;ExitCode=$process.ExitCode;Utc=[DateTime]::UtcNow.ToString('o')}|
    ConvertTo-Json|Set-Content -LiteralPath $ResultPath
  if($paired){Write-Host 'PASS: phone paired. Return to MYOON and confirm in chat.'}
  else{Write-Host 'Pairing did not complete. Report only this failure; do not share the code.'}
}catch{
  [pscustomobject]@{Paired=$false;Failure='Pairing stopped safely';Utc=[DateTime]::UtcNow.ToString('o')}|
    ConvertTo-Json|Set-Content -LiteralPath $ResultPath
  Write-Host 'Pairing stopped safely. No app or account data changed.'
}finally{
  $code=$null;$stdout=$null;$stderr=$null
  [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
  $secret.Dispose()
  if($process){$process.Dispose()}
}
Read-Host 'Press Enter to close this window'|Out-Null
