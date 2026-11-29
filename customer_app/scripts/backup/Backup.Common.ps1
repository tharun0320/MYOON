#Requires -Version 7.0
Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$RecoveryRoot='C:\Users\Tharun\MYOON-Private-Recovery'
$PgBin='C:\Program Files\PostgreSQL\17\bin'
$SevenZip='C:\Program Files\7-Zip\7z.exe'
$DockerExe='C:\Program Files\Docker\Docker\resources\bin\docker.exe'
$ProjectRef='lwjkngivfhgkliqiucwv'
$DummySHA256='8E877060AA721D1ABA003D055B1C9194A9B67E0CD1B29413BDA17F450B3135BE'
$SupabaseCliSha256='81710C292B3DEFBFE05D990D46A56501C1BE33528B0A113FF39531C2C8EE6DE9'
$LocalImage='sha256:c141fd17ac6a76c4323e90b3aee8ff1a23d2e89e547c2b963cfadc309c079cc2'
$RequiredPayload=@('database.dump','inventory.json','roles.reference.sql','storage-index.json','tool-results.json')
function Resolve-SupabaseCli([string[]]$CandidatePaths) {
    $candidates=if($CandidatePaths){$CandidatePaths}else{@(
        'C:/Users/Tharun/AppData/Local/Packages/OpenAI.Codex_2p2nqsd0c76g0/LocalCache/Local/npm-cache/_npx/b118335b4cfa220d/node_modules/@supabase/cli-windows-x64/bin/supabase.exe',
        'C:/Users/Tharun/AppData/Local/npm-cache/_npx/b118335b4cfa220d/node_modules/@supabase/cli-windows-x64/bin/supabase.exe'
    )}
    $resolved=@($candidates|Where-Object {Test-Path -LiteralPath $_ -PathType Leaf})
    if($resolved.Count -eq 0){throw 'Approved Supabase CLI v3 executable missing'}
    $cli=$resolved[0]
    if((Get-FileHash -LiteralPath $cli).Hash -cne $SupabaseCliSha256){throw 'Storage tool changed'}
    return $cli
}
function Confirm-Operation([string]$Phrase) {
    if([Console]::IsInputRedirected){throw 'Use a private interactive PowerShell console'}
    if((Read-Host "Type exactly: $Phrase") -cne $Phrase){throw 'Cancelled'}
}
function Assert-PrivatePath([string]$Path) {
    $root=[IO.Path]::GetFullPath($RecoveryRoot).TrimEnd('\');$full=[IO.Path]::GetFullPath($Path)
    if(!$full.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)){throw 'Outside private recovery root'}
    $cursor=$full
    while($cursor){if((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Reparse path rejected'};$cursor=Split-Path -Parent $cursor}
    return $full
}
function Assert-PrivateAcl([string]$Path) {
    $acl=Get-Acl -LiteralPath $Path;$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $allowed=@($sid,'S-1-5-18','S-1-5-32-544')
    $owner=if($acl.Owner -match '^S-1-'){$acl.Owner}else{([Security.Principal.NTAccount]::new($acl.Owner)).Translate([Security.Principal.SecurityIdentifier]).Value}
    if($owner -notin $allowed){throw 'Unexpected private-path owner'}
    foreach($rule in $acl.Access){$identity=$rule.IdentityReference.Translate([Security.Principal.SecurityIdentifier]).Value;if($rule.AccessControlType -eq 'Allow' -and $identity -notin $allowed){throw 'Overbroad private-path permissions'}}
}
function Assert-DiskFacts([int]$Encrypted,[int]$Protection,[long]$Free) {
    if($Encrypted -ne 100 -or $Protection -ne 1){throw 'Disk encryption/protection not verified'}
    if($Free -lt 5GB){throw 'At least 5 GiB free space required'}
}
function Assert-HostSafety([switch]$DummyOnly) {
    Assert-PrivatePath (Join-Path $RecoveryRoot 'path-check')|Out-Null;Assert-PrivateAcl $RecoveryRoot
    $drive=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($RecoveryRoot))
    if($drive.DriveType -ne 'Fixed' -or $drive.AvailableFreeSpace -lt 5GB){throw 'Private local disk/free-space prerequisite failed'}
    if(!$DummyOnly){$bitlocker=Get-BitLockerVolume -MountPoint $drive.Name -ErrorAction Stop;Assert-DiskFacts $bitlocker.EncryptionPercentage ([int]$bitlocker.ProtectionStatus) $drive.AvailableFreeSpace}
}
function New-PrivateRun([string]$Prefix) {
    if($Prefix -notmatch '^[a-z-]+$'){throw 'Unsafe run prefix'}
    $path=Assert-PrivatePath (Join-Path $RecoveryRoot ($Prefix+'-'+[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')))
    if(Test-Path -LiteralPath $path){throw 'Refuse overwrite'}
    New-Item -ItemType Directory -Path $path|Out-Null;$sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    & icacls $path /inheritance:r /grant:r "*${sid}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' *> $null
    if($LASTEXITCODE -ne 0){throw 'Private ACL creation failed'};Assert-PrivateAcl $path;return $path
}
function Assert-PayloadPath([string]$Path) {
    if(!$Path -or $Path.Length -gt 200 -or $Path -notmatch '^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$'){throw 'Unsafe payload path'}
    foreach($part in $Path.Split('/')){if($part -in @('.','..') -or $part.EndsWith('.') -or $part -match '^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])(\.|$)'){throw 'Unsafe Windows path segment'}}
}
function Assert-Keys($Object,[string[]]$Keys) {
    if($Object -isnot [Collections.IDictionary]){throw 'Expected JSON object'}
    if(@($Object.Keys|Where-Object {$_ -notin $Keys}).Count -or @($Keys|Where-Object {!$Object.Contains($_)}).Count){throw 'Unexpected/missing JSON fields'}
}
function Read-PrivateJson([string]$Path,[long]$MaxBytes=1MB) {
    Assert-PrivatePath $Path|Out-Null;Assert-PrivateAcl $Path
    if((Get-Item -LiteralPath $Path).Length -gt $MaxBytes){throw 'JSON too large'}
    try{$parsed=Get-Content -LiteralPath $Path -Raw|ConvertFrom-Json -AsHashtable -NoEnumerate -Depth 100}catch{throw 'Invalid private JSON; contents suppressed'}
    return ,$parsed
}
function Get-CanonicalHash($Value) {
    function Order-Value($v){if($v -is [Collections.IDictionary]){$o=[ordered]@{};foreach($k in @($v.Keys|Sort-Object -CaseSensitive)){$o[$k]=Order-Value $v[$k]};return $o};if($v -is [array]){return ,@($v|ForEach-Object {Order-Value $_})};return $v}
    $json=ConvertTo-Json -InputObject (Order-Value $Value) -Depth 100 -Compress
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($json)))
}
function Invoke-PrivateTool([string]$Exe,[string[]]$ToolArgs,[string]$Log,[switch]$Interactive,[int]$TimeoutSeconds=300,[hashtable]$Environment=@{},[switch]$ClearPgEnvironment,[switch]$ReturnOutput) {
    foreach($arg in $ToolArgs){if($arg -match '^-p.+' -or $arg -match '^--password=' -or $arg -match 'postgres(ql)?://'){throw 'Credential-bearing/ambiguous arguments rejected'}}
    if($Interactive -and ([Console]::IsInputRedirected -or [IO.Path]::GetFullPath($Exe) -ine [IO.Path]::GetFullPath($SevenZip))){throw 'Only 7-Zip may use private interactive console input'}
    $info=[Diagnostics.ProcessStartInfo]::new($Exe);$info.UseShellExecute=$false;$info.CreateNoWindow=$false
    $info.RedirectStandardOutput=$true;$info.RedirectStandardError=!$Interactive;$info.RedirectStandardInput=!$Interactive
    $info.StandardOutputEncoding=[Text.UTF8Encoding]::new($false)
    foreach($arg in $ToolArgs){$info.ArgumentList.Add($arg)}
    if($ClearPgEnvironment){foreach($key in @($info.Environment.Keys|Where-Object {$_ -like 'PG*'})){$info.Environment.Remove($key)|Out-Null}}
    foreach($key in $Environment.Keys){$info.Environment[$key]=$Environment[$key]}
    $start=[DateTime]::UtcNow;$p=[Diagnostics.Process]::Start($info);if(!$Interactive){$p.StandardInput.Close()}
    $outTask=$p.StandardOutput.ReadToEndAsync();$errTask=if($Interactive){$null}else{$p.StandardError.ReadToEndAsync()};$timedOut=!$p.WaitForExit($TimeoutSeconds*1000)
    if($timedOut){$p.Kill($true);$p.WaitForExit()}
    $stdout=$outTask.GetAwaiter().GetResult();$stderr=if($Interactive){''}else{$errTask.GetAwaiter().GetResult()};$code=$p.ExitCode;$p.Dispose()
    # 7-Zip prompts remain visible on the private console (hidden keystrokes).
    # Its warnings return nonzero; SQL/other tools still have all stderr captured privately in memory.
    $promptOnly=$Interactive -and ($stderr -replace '(?im)(Enter password[^\r\n]*|Verify password[^\r\n]*|Password[^\r\n]*)','').Trim().Length -eq 0
    $warning=($stdout -match '(?im)^\s*(?:[A-Za-z_][^:\r\n]*:\s*)?(WARNING|ERROR|FATAL|PANIC)(?:\s*:|\s|$)') -or (!$promptOnly -and ![string]::IsNullOrWhiteSpace($stderr))
    $record=@{Utc=$start.ToString('o');CompletedUtc=[DateTime]::UtcNow.ToString('o');Tool=[IO.Path]::GetFileName($Exe);ExitCode=$code;TimedOut=$timedOut;WarningDetected=$warning}
    if($Log){Assert-PrivatePath $Log|Out-Null;$record|ConvertTo-Json|Set-Content -LiteralPath $Log -Encoding utf8}
    if($timedOut -or $code -ne 0 -or $warning){throw 'Tool failure/timeout/warning; raw output suppressed; partial data retained privately'}
    if($ReturnOutput){return $stdout}
}
function Assert-DockerFacts([string]$Context,[string]$Endpoint,[string[]]$Overrides) {
    if($Context -cne 'desktop-linux' -or $Endpoint -cne 'npipe:////./pipe/dockerDesktopLinuxEngine' -or $Overrides.Count){throw 'Only the unoverridden local desktop-linux engine is permitted'}
}
function Assert-LocalDocker {
    $overrides=@(Get-ChildItem Env:|Where-Object {$_.Name -match '^(DOCKER|COMPOSE)_'}|Select-Object -ExpandProperty Name)
    $docker=$DockerExe
    if(!(Test-Path -LiteralPath $docker -PathType Leaf)){throw 'Expected Docker Desktop executable missing'}
    $context=(Invoke-PrivateTool $docker @('context','show') '' -ReturnOutput).Trim()
    $endpoint=(Invoke-PrivateTool $docker @('context','inspect','desktop-linux','--format','{{.Endpoints.docker.Host}}') '' -ReturnOutput).Trim()
    Assert-DockerFacts $context $endpoint $overrides;return $docker
}
function Assert-DockerStorage([switch]$DummyOnly) {
    # Support only the inspected Docker Desktop WSL default; custom layouts need review.
    $base=Join-Path $env:LOCALAPPDATA 'Docker/wsl'
    $distros=@(Get-ChildItem HKCU:/Software/Microsoft/Windows/CurrentVersion/Lxss -ErrorAction Stop|ForEach-Object {Get-ItemProperty $_.PSPath}|Where-Object {$_.PSObject.Properties['DistributionName'] -and $_.DistributionName -eq 'docker-desktop'})
    if($distros.Count -ne 1 -or $distros[0].BasePath.Replace('\\?\','').TrimEnd('\') -ine (Join-Path $base 'main')){throw 'Unverified Docker backing storage layout'}
    foreach($file in @((Join-Path $env:APPDATA 'Docker/settings-store.json'),'C:/ProgramData/DockerDesktop/admin-settings.json')){
        if(Test-Path -LiteralPath $file){
            $config=Get-Content -LiteralPath $file -Raw|ConvertFrom-Json -AsHashtable
            function Check-StorageSettings($value){
                if($value -is [Collections.IDictionary]){foreach($key in $value.Keys){
                    if($key -match '(?i)(disk|data).*(folder|path|location)|wslDataRoot' -and $value[$key]){throw 'Custom Docker disk setting requires separate review'}
                    Check-StorageSettings $value[$key]
                }}
            }
            Check-StorageSettings $config
        }
    }
    foreach($path in @((Join-Path $base 'main/ext4.vhdx'),(Join-Path $base 'disk/docker_data.vhdx'))){
        if(!(Test-Path -LiteralPath $path -PathType Leaf)){throw 'Expected local Docker disk missing'}
        $cursor=[IO.Path]::GetFullPath($path)
        while($cursor){if((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Redirected Docker storage rejected'};$cursor=Split-Path -Parent $cursor}
        if([IO.Path]::GetPathRoot($path) -ine [IO.Path]::GetPathRoot($RecoveryRoot)){throw 'Separate Docker storage drive needs review'}
    }
    $wslConfig=Join-Path $env:USERPROFILE '.wslconfig'
    if((Test-Path -LiteralPath $wslConfig) -and ((Get-Content -LiteralPath $wslConfig -Raw) -match '(?im)^\s*swapFile\s*=')){throw 'Custom WSL swap location requires encryption review'}
    Assert-HostSafety -DummyOnly:$DummyOnly
}
function Assert-Migrations($Migrations) {
    $versions=@('20261029172036','20261104060738','20261105085901','20261105183422','20261106053715','20261106175528','20261107071409','20261107135333')
    $hashes=@('34A6C9CD2D2E7A04F378CB27E5EE5FDDB4AD54EA3DC40013A8C16E74FEE97AF8','4FC463B44209FD7D93C3621852C16FF306E7D6587F900C716A168D8A7F2D594C','498F20AD201DC15471C738956477BEC3A02BE2DFE87ABA2719FE396F95AC82F5','5FD05215EC0ED30F935055D83A8EFB1EE01B079441FFF19CE2633E46FD88F1BB','68B143985339B84979EB60E23F36A63AD50536B3EB299A391151C7C84BD7C51B','9A86CC1214A2FD563B6184E9BBB21178918052E584127EC7053BEC1D840E15D2','7361CCEB2F0A14D403BC244631FA2F67B7466FF96FF342BEA989823243260BD0','BEC0179C5DD391815C51BB0B0E4ADBB48E30496336BED0E6721C51BFA07D7DE4')
    if(@($Migrations).Count -ne 8){throw 'Migration baseline changed'}
    for($i=0;$i -lt 8;$i++){if($Migrations[$i].Version -cne $versions[$i] -or $Migrations[$i].SHA256.ToUpperInvariant() -cne $hashes[$i]){throw 'Migration version/checksum mismatch'}}
}
function Assert-SourceInventory($Inventory) {
    Assert-Keys $Inventory @('FormatVersion','Profile','Project','Metadata','TableData','Storage')
    if($Inventory.FormatVersion -ne 2 -or $Inventory.Project -cne $ProjectRef -or $Inventory.Profile -notin @('HOSTED_DEV','DUMMY')){throw 'Inventory identity rejected'}
    if($Inventory.Profile -eq 'DUMMY'){Assert-Keys $Inventory.Metadata @('SourceSHA256');if($Inventory.Metadata.SourceSHA256 -cne $DummySHA256 -or @($Inventory.Storage).Count -or $Inventory.TableData.Count){throw 'Unexpected dummy scope'};return}
    $m=$Inventory.Metadata
    foreach($key in @('Migrations','Schemas','Tables','Sequences','Roles','Functions','Triggers','Policies','Extensions','ForeignTables','LargeObjects','VaultRecords','ServerVersion')){if(!$m.Contains($key)){throw 'Missing source metadata'}}
    Assert-Migrations $m.Migrations
    if($m.ServerVersion -notmatch '^17\.11' -or $m.ForeignTables -ne 0 -or $m.LargeObjects -ne 0 -or $m.VaultRecords -ne 0){throw 'Unsupported source configuration'}
    foreach($schema in @('public','cart_private','address_private','auth','storage','extensions','supabase_migrations','vault')){if($schema -notin $m.Schemas){throw 'Missing schema dependency'}}
    foreach($table in @('auth.users','auth.identities','public.profiles','public.customer_carts','public.cart_lines','public.customer_addresses','storage.buckets','storage.objects','supabase_migrations.schema_migrations')){if($table -notin @($m.Tables|ForEach-Object {$_.Identity})){throw 'Missing required table'}}
    if(!@($m.Roles).Count -or !@($m.Functions).Count -or !@($m.Triggers).Count -or !@($m.Policies).Count -or !@($m.Extensions).Count){throw 'Incomplete security/dependency inventory'}
    foreach($requiredRole in @('anon','authenticated','authenticator','service_role','postgres','supabase_admin')){if($requiredRole -notin @($m.Roles|ForEach-Object {$_[0]})){throw 'Required platform role missing'}}
    foreach($owned in @('public.customer_carts','public.cart_lines','public.customer_addresses')){if(@($m.Tables|Where-Object {$_.Identity -ceq $owned -and $_.RLS -eq $true}).Count -ne 1){throw 'Customer RLS boundary missing'}}
    $identities=@($m.Tables|ForEach-Object {$_.Identity})+@($m.Sequences|ForEach-Object {$_.Identity})
    if((@($Inventory.TableData.Keys|Sort-Object) -join '|') -cne (@($identities|Sort-Object) -join '|')){throw 'Incomplete table/sequence inventory'}
    foreach($stat in $Inventory.TableData.Values){if($stat.Rows -lt 0 -or $stat.Bytes -lt 0 -or $stat.SHA256 -notmatch '^[A-Fa-f0-9]{64}$'){throw 'Invalid table fingerprint'}}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach($o in $Inventory.Storage){
        Assert-Keys $o @('Bucket','Key','Version','Bytes','LocalPath')
        if($o.Bucket -notmatch '^[A-Za-z0-9_-]+$' -or $o.Key -notmatch '^[A-Za-z0-9_. /-]+$' -or @($o.Key.Split('/')|Where-Object {$_ -in @('','.','..')}).Count -or !$o.Version -or $o.Bytes -lt 0){throw 'Unsupported Storage scope'}
        $expected='storage/'+(Get-CanonicalHash @($o.Bucket,$o.Key)).ToLowerInvariant()+'.bin'
        if($o.LocalPath -cne $expected -or !$seen.Add($o.LocalPath)){throw 'Storage mapping collision'}
    }
}
function Assert-Manifest($Manifest) {
    Assert-Keys $Manifest @('FormatVersion','Profile','Project','CreatedUtc','Files')
    if($Manifest.FormatVersion -ne 2 -or $Manifest.Profile -notin @('DUMMY','HOSTED_DEV') -or $Manifest.Project -cne $ProjectRef){throw 'Unsupported package format/profile'}
    $date=[DateTimeOffset]::MinValue;if(![DateTimeOffset]::TryParse($Manifest.CreatedUtc,[ref]$date)){throw 'Invalid package date'}
    if($Manifest.Files -isnot [array] -or $Manifest.Files.Count -lt $RequiredPayload.Count -or $Manifest.Files.Count -gt 10000){throw 'Invalid payload count'}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);[long]$total=0
    foreach($file in $Manifest.Files){
        Assert-Keys $file @('Path','Bytes','SHA256');Assert-PayloadPath $file.Path
        if(!$seen.Add($file.Path) -or ($file.Bytes -isnot [long] -and $file.Bytes -isnot [int]) -or $file.Bytes -lt 0 -or $file.SHA256 -notmatch '^[A-Fa-f0-9]{64}$'){throw 'Invalid file manifest'}
        if($file.Path -notin $RequiredPayload -and $file.Path -notmatch '^storage/[a-f0-9]{64}\.bin$'){throw 'Unexpected payload'};$total+=$file.Bytes
    }
    if($total -gt 4GB -or @($RequiredPayload|Where-Object {!$seen.Contains($_)}).Count){throw 'Missing/oversized payload'}
}
function Assert-ArchiveEntries($Entries,[long]$MaxBytes=4GB) {
    if(!@($Entries).Count -or @($Entries).Count -gt 10002){throw 'Archive entry limit'}
    $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);[long]$sum=0
    foreach($e in $Entries){
        Assert-PayloadPath $e.Path
        if(!$seen.Add($e.Path) -or $e.Contains('Symbolic Link') -or $e.Contains('Hard Link') -or ($e.Contains('Mode') -and $e.Mode -match '^l')){throw 'Duplicate/link entry rejected'}
        if($e.Folder -eq '+'){if($e.Path -cne 'storage'){throw 'Unexpected archive directory'};continue}
        if($e.Path -notin ($RequiredPayload+@('manifest.json')) -and $e.Path -notmatch '^storage/[a-f0-9]{64}\.bin$'){throw 'Unexpected archive file'}
        [long]$size=0;if(![long]::TryParse([string]$e.Size,[ref]$size) -or $size -lt 0){throw 'Invalid archive size'};$sum+=$size
        if($e.Path -eq 'manifest.json' -and $size -gt 1MB){throw 'Oversized manifest'}
    }
    if($sum -gt $MaxBytes -or !$seen.Contains('manifest.json')){throw 'Archive size/manifest rejected'}
}
function Get-ArchiveEntries([string]$Archive,[string]$Log) {
    Write-Host 'Enter the archive password privately for header inspection.'
    $listing=Invoke-PrivateTool $SevenZip @('l','-slt','-ba','-sccUTF-8',$Archive) $Log -Interactive -ReturnOutput
    $entries=@();foreach($block in ($listing -split '\r?\n\r?\n')){$e=@{};foreach($line in ($block -split '\r?\n')){if($line -match '^([^=]+) = (.*)$'){$e[$matches[1].Trim()]=$matches[2]}};if($e.Contains('Path')){$e.Path=$e.Path.Replace('\','/');if(!$e.Contains('Folder')){$e.Folder=if($e.Attributes -match '^D'){'+'}else{'-'}};$entries+=,$e}}
    Assert-ArchiveEntries $entries;return ,$entries
}
function Get-PayloadManifest([string]$Directory) {
    return @(Get-ChildItem -LiteralPath $Directory -Force -File -Recurse|ForEach-Object {Assert-PrivatePath $_.FullName|Out-Null;@{Path=[IO.Path]::GetRelativePath($Directory,$_.FullName).Replace('\','/');Bytes=$_.Length;SHA256=(Get-FileHash -LiteralPath $_.FullName).Hash}}|Sort-Object {$_.Path})
}
function Assert-Payload([string]$Directory,$Manifest) {
    Assert-Manifest $Manifest
    $actual=@(Get-PayloadManifest $Directory|Where-Object {$_.Path -ne 'manifest.json'})
    if((Get-CanonicalHash $actual) -cne (Get-CanonicalHash @($Manifest.Files|Sort-Object {$_.Path}))){throw 'Payload bytes/file set mismatch'}
    $inventory=Read-PrivateJson (Join-Path $Directory 'inventory.json') 32MB;Assert-SourceInventory $inventory
    if($inventory.Profile -cne $Manifest.Profile){throw 'Profile mismatch'}
    if($Manifest.Profile -eq 'DUMMY' -and (Get-FileHash -LiteralPath (Join-Path $Directory 'database.dump')).Hash -cne $DummySHA256){throw 'Unexpected dummy database content'}
    if($Manifest.Profile -eq 'DUMMY' -and (Get-Content -LiteralPath (Join-Path $Directory 'roles.reference.sql') -Raw).Trim() -cne 'DUMMY ONLY: no database roles or customer data exported.'){throw 'Unexpected dummy role content'}
    $storage=Read-PrivateJson (Join-Path $Directory 'storage-index.json') 8MB
    if((Get-CanonicalHash $storage) -cne (Get-CanonicalHash @($inventory.Storage))){throw 'Storage index mismatch'}
    $paths=@($Manifest.Files|Where-Object {$_.Path -like 'storage/*'}|ForEach-Object {$_.Path}|Sort-Object)
    if(($paths -join '|') -cne (@($inventory.Storage|ForEach-Object {$_.LocalPath}|Sort-Object) -join '|')){throw 'Storage payload coverage mismatch'}
    foreach($o in $inventory.Storage){if((Get-Item -LiteralPath (Join-Path $Directory $o.LocalPath)).Length -ne $o.Bytes){throw 'Storage byte size mismatch'}}
    $results=Read-PrivateJson (Join-Path $Directory 'tool-results.json') 1MB
    if($results -isnot [array] -or !$results.Count -or @($results|Where-Object {$_.ExitCode -ne 0 -or $_.WarningDetected -or $_.TimedOut}).Count){throw 'Incomplete/failed tool evidence'}
}
function Assert-Sidecar($Record,[string]$Name) {
    Assert-Keys $Record @('FormatVersion','Archive','Profile','CreatedUtc','Bytes','SHA256','Status','Restore')
    if($Record.FormatVersion -ne 2 -or $Record.Archive -cne $Name -or $Record.Profile -notin @('DUMMY','HOSTED_DEV') -or $Record.Bytes -le 0 -or $Record.SHA256 -notmatch '^[A-Fa-f0-9]{64}$' -or $Record.Status -notin @('ENCRYPTED_UNVERIFIED','DECRYPT_HASH_VERIFIED')){throw 'Invalid sidecar'}
}
function Get-BackupArchive([string]$Name) {
    if($Name -notmatch '^myoon-(dev|dummy)-[0-9]{8}T[0-9]{13}Z\.7z$'){throw 'Invalid archive filename'}
    $path=Assert-PrivatePath (Join-Path $RecoveryRoot $Name)
    foreach($p in @($path,($path+'.json'))){Assert-PrivatePath $p|Out-Null;if(!(Test-Path -LiteralPath $p -PathType Leaf)){throw 'Archive/sidecar pair missing'};Assert-PrivateAcl $p}
    $record=Read-PrivateJson ($path+'.json');Assert-Sidecar $record $Name
    if((Get-Item -LiteralPath $path).Length -ne $record.Bytes -or (Get-FileHash -LiteralPath $path).Hash -cne $record.SHA256){throw 'Archive identity mismatch'};return $path
}

# Future hosted execution only. No SQL is executed when this helper is imported.
function Get-SourceInventory([hashtable]$Connection,[string]$Run,[string]$Label) {
    function Query-Inventory([string]$Sql,[string]$Part) {
        $file=Join-Path $Run ($Label+'-'+$Part+'.json')
        Invoke-PrivateTool "$PgBin/psql.exe" @('-X','-q','-w','-At','-v','ON_ERROR_STOP=1','-c',("BEGIN READ ONLY; "+$Sql+"; COMMIT;"),'-o',$file) (Join-Path $Run ($Label+'-'+$Part+'.log')) -Environment $Connection -ClearPgEnvironment -TimeoutSeconds 180
        return (Read-PrivateJson $file 32MB)
    }
    $metadataSql=@'
SELECT jsonb_build_object(
 'ServerVersion',current_setting('server_version'),
 'Schemas',(SELECT jsonb_agg(nspname ORDER BY nspname) FROM pg_namespace WHERE nspname NOT LIKE 'pg_%' AND nspname<>'information_schema'),
 'Migrations',(SELECT jsonb_agg(jsonb_build_object('Version',version,'SHA256',encode(sha256(convert_to(array_to_string(statements,E'\n'),'UTF8')),'hex')) ORDER BY version) FROM supabase_migrations.schema_migrations),
 'Tables',(SELECT jsonb_agg(jsonb_build_object('Identity',format('%I.%I',n.nspname,c.relname),'Owner',pg_get_userbyid(c.relowner),'RLS',c.relrowsecurity,'ForceRLS',c.relforcerowsecurity,'ACL',c.relacl::text,'Columns',(SELECT jsonb_agg(jsonb_build_array(a.attname,format_type(a.atttypid,a.atttypmod),a.attnotnull,pg_get_expr(d.adbin,d.adrelid)) ORDER BY a.attnum) FROM pg_attribute a LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum WHERE a.attrelid=c.oid AND a.attnum>0 AND NOT a.attisdropped),'Constraints',(SELECT jsonb_agg(pg_get_constraintdef(x.oid) ORDER BY x.conname) FROM pg_constraint x WHERE x.conrelid=c.oid),'Indexes',(SELECT jsonb_agg(indexdef ORDER BY indexname) FROM pg_indexes WHERE schemaname=n.nspname AND tablename=c.relname)) ORDER BY n.nspname,c.relname) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE c.relkind IN ('r','p') AND n.nspname NOT LIKE 'pg_%' AND n.nspname<>'information_schema'),
 'Sequences',(SELECT coalesce(jsonb_agg(jsonb_build_object('Identity',format('%I.%I',schemaname,sequencename),'Definition',to_jsonb(s)-'last_value') ORDER BY schemaname,sequencename),'[]'::jsonb) FROM pg_sequences s WHERE schemaname NOT LIKE 'pg_%' AND schemaname<>'information_schema'),
 'Roles',(SELECT jsonb_agg(jsonb_build_array(rolname,rolsuper,rolinherit,rolcreaterole,rolcreatedb,rolcanlogin,rolreplication,rolbypassrls,rolconfig,(SELECT jsonb_agg(jsonb_build_array(pg_get_userbyid(roleid),admin_option) ORDER BY roleid) FROM pg_auth_members WHERE member=r.oid)) ORDER BY rolname) FROM pg_roles r),
 'Functions',(SELECT jsonb_agg(jsonb_build_array(n.nspname,p.proname,pg_get_function_identity_arguments(p.oid),pg_get_userbyid(p.proowner),p.prosecdef,p.proconfig,p.proacl::text,encode(sha256(convert_to(pg_get_functiondef(p.oid),'UTF8')),'hex')) ORDER BY n.nspname,p.proname,p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname NOT LIKE 'pg_%' AND n.nspname<>'information_schema' AND p.prokind IN ('f','p')),
 'Triggers',(SELECT jsonb_agg(jsonb_build_array(t.tgrelid::regclass::text,t.tgname,pg_get_triggerdef(t.oid),t.tgenabled) ORDER BY t.tgrelid,t.tgname) FROM pg_trigger t WHERE NOT t.tgisinternal),
 'Policies',(SELECT jsonb_agg(to_jsonb(p) ORDER BY schemaname,tablename,policyname) FROM pg_policies p),
 'Extensions',(SELECT jsonb_agg(jsonb_build_array(e.extname,e.extversion,n.nspname) ORDER BY e.extname) FROM pg_extension e JOIN pg_namespace n ON n.oid=e.extnamespace),
 'SecurityOther',jsonb_build_object('DefaultACL',(SELECT jsonb_agg(to_jsonb(d) ORDER BY oid) FROM pg_default_acl d),'Views',(SELECT jsonb_agg(to_jsonb(v) ORDER BY schemaname,viewname) FROM pg_views v WHERE schemaname NOT LIKE 'pg_%' AND schemaname<>'information_schema')),
 'ForeignTables',(SELECT count(*) FROM pg_foreign_table),
 'LargeObjects',(SELECT count(*) FROM pg_largeobject_metadata),
 'VaultRecords',(SELECT count(*) FROM vault.secrets))
'@
    $metadata=Query-Inventory $metadataSql 'metadata'
    $tableData=@{}
    foreach($table in (@($metadata.Tables)+@($metadata.Sequences))){
        # Identifier originates from format(%I.%I), never from user input.
        $id=$table.Identity
        if($id -notmatch '^[A-Za-z_][A-Za-z0-9_]*\.[A-Za-z_][A-Za-z0-9_]*$'){throw 'Unsupported table identifier'}
        $query="SELECT jsonb_build_object('Rows',count(*),'Bytes',pg_total_relation_size('$id'::regclass),'SHA256',encode(sha256(convert_to(coalesce(jsonb_agg(to_jsonb(t) ORDER BY to_jsonb(t)::text),'[]'::jsonb)::text,'UTF8')),'hex')) FROM (SELECT * FROM $id) t"
        $tableData[$id]=Query-Inventory $query ('table-'+(Get-CanonicalHash $id).Substring(0,16))
    }
    $objects=Query-Inventory "SELECT coalesce(jsonb_agg(jsonb_build_object('Bucket',bucket_id,'Key',name,'Version',to_jsonb(o)->>'version','Bytes',(metadata->>'size')::bigint) ORDER BY bucket_id,name),'[]'::jsonb) FROM storage.objects o" 'storage'
    foreach($o in $objects){$o.LocalPath='storage/'+(Get-CanonicalHash @($o.Bucket,$o.Key)).ToLowerInvariant()+'.bin'}
    $inventory=@{FormatVersion=2;Profile='HOSTED_DEV';Project=$ProjectRef;Metadata=$metadata;TableData=$tableData;Storage=@($objects)}
    Assert-SourceInventory $inventory
    return $inventory
}

function Assert-DumpCoverage([string]$Toc,$Inventory,[string]$RolesText) {
    $tables=@();$data=@()
    foreach($line in ($Toc -split '\r?\n')){
        if($line -match '^\d+;\s+\d+\s+\d+\s+TABLE DATA\s+(\S+)\s+(\S+)\s+\S+\s*$'){$data+=($matches[1]+'.'+$matches[2])}
        elseif($line -match '^\d+;\s+\d+\s+\d+\s+TABLE\s+(\S+)\s+(\S+)\s+\S+\s*$'){$tables+=($matches[1]+'.'+$matches[2])}
    }
    if($Inventory.Profile -eq 'DUMMY'){
        if(($tables -join '|') -cne 'myoon_local_smoke.persistence_probe' -or ($data -join '|') -cne 'myoon_local_smoke.persistence_probe'){throw 'Unexpected dummy archive coverage'};return
    }
    $expected=@($Inventory.Metadata.Tables|ForEach-Object {$_.Identity})
    if(@(($tables+$data)|Where-Object {$_ -notin $expected}).Count){throw 'Dump has unexpected tables'}
    # Extension-owned tables may be created by CREATE EXTENSION; core tables must be explicit.
    $core=@($expected|Where-Object {$_ -match '^(auth|public|cart_private|address_private|storage|supabase_migrations)\.'})
    foreach($id in $core){if($id -notin $tables -or $id -notin $data){throw 'Missing core/Auth/Storage/history schema or data in dump'}}
    foreach($role in $Inventory.Metadata.Roles){
        $name=[string]$role[0];if($name -like 'pg_*'){continue}
        $quoted='"'+$name.Replace('"','""')+'"'
        if($RolesText -notmatch ('(?m)^CREATE ROLE '+[regex]::Escape($quoted)+';\r?$')){throw 'Role reference incomplete'}
    }
}
