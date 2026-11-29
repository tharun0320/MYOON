#Requires -Version 7.0
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../Backup.Common.ps1"
$script:Passed=0; $script:Failed=0
function Check([string]$Name,[scriptblock]$Body) {
    try { & $Body; $script:Passed++; Write-Host "PASS $Name" }
    catch { $script:Failed++; Write-Host "FAIL $Name" }
}
function Reject([scriptblock]$Body) { $rejected=$false; try { & $Body } catch { if($_.Exception -is [Management.Automation.CommandNotFoundException]){throw};$rejected=$true }; if(!$rejected){throw 'Expected rejection'} }
Check 'relative path accepted' { Assert-PayloadPath 'storage/abc.bin' | Out-Null }
foreach($bad in @('../x','a/../x','/absolute','C:/x','a\x','a//x','a:stream','a./x','CON','a/*','a/./b')) {
    $case=$bad; Check "unsafe path $case" { Reject { Assert-PayloadPath $case } }
}
Check 'missing manifest rejected' { Reject { Assert-Manifest @{FormatVersion=2} } }
Check 'remote Docker endpoint rejected' { Reject { Assert-DockerFacts 'desktop-linux' 'tcp://remote:2375' @() } }
Check 'Docker override rejected' { Reject { Assert-DockerFacts 'desktop-linux' 'npipe:////./pipe/dockerDesktopLinuxEngine' @('DOCKER_HOST') } }
Check 'correct Docker endpoint accepted' { Assert-DockerFacts 'desktop-linux' 'npipe:////./pipe/dockerDesktopLinuxEngine' @() }
Check 'unencrypted disk rejected' { Reject { Assert-DiskFacts 100 0 50000000000 } }
Check 'insufficient disk rejected' { Reject { Assert-DiskFacts 100 1 100 } }
Check 'protected disk accepted' { Assert-DiskFacts 100 1 50000000000 }
Check 'wrong migration set rejected' { Reject { Assert-Migrations @() } }
Check 'empty archive entries rejected' { Reject { Assert-ArchiveEntries @() 1 } }
Check 'unexpected archive entry rejected' { Reject { Assert-ArchiveEntries @(@{Path='../outside';Size=1;Folder='-'}) 100 } }
Check 'empty inventory rejected' { Reject { Assert-SourceInventory @{} } }
Check 'old sidecar rejected' { Reject { Assert-Sidecar @{SHA256=('A'*64)} 'myoon-dev-20261109T0000000000000Z.7z' } }
function Valid-Manifest {
    @{FormatVersion=2;Profile='DUMMY';Project=$ProjectRef;CreatedUtc=[DateTime]::UtcNow.ToString('o');Files=@($RequiredPayload|ForEach-Object {@{Path=$_;Bytes=1;SHA256=('A'*64)}})}
}
Check 'complete manifest accepted' { Assert-Manifest (Valid-Manifest) }
Check 'missing required file rejected' {$m=Valid-Manifest;$m.Files=@($m.Files|Where-Object {$_.Path -ne 'database.dump'});Reject {Assert-Manifest $m}}
Check 'duplicate file rejected' {$m=Valid-Manifest;$m.Files+=@($m.Files[0]);Reject {Assert-Manifest $m}}
Check 'unexpected file rejected' {$m=Valid-Manifest;$m.Files+=@(@{Path='steal.sql';Bytes=1;SHA256=('A'*64)});Reject {Assert-Manifest $m}}
Check 'negative size rejected' {$m=Valid-Manifest;$m.Files[0].Bytes=-1;Reject {Assert-Manifest $m}}
Check 'invalid digest rejected' {$m=Valid-Manifest;$m.Files[0].SHA256='not-a-hash';Reject {Assert-Manifest $m}}
Check 'unexpected profile rejected' {$m=Valid-Manifest;$m.Profile='PRODUCTION';Reject {Assert-Manifest $m}}
Check 'unknown manifest field rejected' {$m=Valid-Manifest;$m.Password='not a secret fixture';Reject {Assert-Manifest $m}}
Check 'hosted dummy metadata rejected' {Reject {Assert-SourceInventory @{FormatVersion=2;Profile='HOSTED_DEV';Project=$ProjectRef;Metadata=@{SourceSHA256=$DummySHA256};TableData=@{};Storage=@()}}}
Check 'valid dummy inventory accepted' {Assert-SourceInventory @{FormatVersion=2;Profile='DUMMY';Project=$ProjectRef;Metadata=@{SourceSHA256=$DummySHA256};TableData=@{};Storage=@()}}
Check 'modified dummy hash rejected' {Reject {Assert-SourceInventory @{FormatVersion=2;Profile='DUMMY';Project=$ProjectRef;Metadata=@{SourceSHA256=('0'*64)};TableData=@{};Storage=@()}}}
Check 'archive links rejected' {Reject {Assert-ArchiveEntries @(@{Path='manifest.json';Size=1;Folder='-';'Symbolic Link'='elsewhere'})}}
Check 'archive directory rejected' {Reject {Assert-ArchiveEntries @(@{Path='private';Size=0;Folder='+'})}}
Check 'canonical dictionary order independent' {if((Get-CanonicalHash @{b=2;a=1}) -cne (Get-CanonicalHash @{a=1;b=2})){throw 'Canonicalization mismatch'}}
Check 'canonical bytes change detected' {if((Get-CanonicalHash @{a=1}) -ceq (Get-CanonicalHash @{a=2})){throw 'Digest failed'}}
# Real child-process controls with harmless fixtures only; no database or network.
$testRun=New-PrivateRun 'hardening-regression'
$pwsh=(Get-Command pwsh -CommandType Application).Source
Check 'warning at exit zero rejected without raw leak' {Reject {Invoke-PrivateTool $pwsh @('-NoProfile','-Command',"[Console]::Error.WriteLine('WARNING synthetic sentinel'); exit 0") "$testRun/warning.log"}}
Check 'stdout warning rejected' {Reject {Invoke-PrivateTool $pwsh @('-NoProfile','-Command',"Write-Output 'WARNING synthetic sentinel'") "$testRun/stdout-warning.log"}}
Check 'nonzero process rejected' {Reject {Invoke-PrivateTool $pwsh @('-NoProfile','-Command','exit 7') "$testRun/nonzero.log"}}
Check 'timeout rejected' {Reject {Invoke-PrivateTool $pwsh @('-NoProfile','-Command','Start-Sleep -Seconds 10') "$testRun/timeout.log" -TimeoutSeconds 1}}
Check 'clean process accepted' {Invoke-PrivateTool $pwsh @('-NoProfile','-Command','exit 0') "$testRun/clean.log"}
Check 'no raw warning in logs' {if(@(Get-ChildItem -LiteralPath $testRun -Filter '*.log'|Select-String -Pattern 'synthetic sentinel').Count){throw 'Raw output leaked'}}
Check 'password argument rejected before process start' {Reject {Invoke-PrivateTool $SevenZip @('t','-pnot-a-real-secret','absent') "$testRun/password.log"}}
Check 'out of root rejected' {Reject {Assert-PrivatePath 'C:/outside.7z'}}
Check 'archive and sidecar pair both validate before deletion' {
    $savedRoot=$RecoveryRoot
    try {
        $RecoveryRoot=$testRun
        $name='myoon-dummy-'+[DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')+'.7z'
        $pair=Join-Path $RecoveryRoot $name
        'harmless path-validation fixture; not an encrypted backup'|Set-Content -LiteralPath $pair
        @{FormatVersion=2;Archive=$name;Profile='DUMMY';CreatedUtc=[DateTime]::UtcNow.ToString('o');Bytes=(Get-Item -LiteralPath $pair).Length;SHA256=(Get-FileHash -LiteralPath $pair).Hash;Status='ENCRYPTED_UNVERIFIED';Restore='NOT_TESTED'}|ConvertTo-Json|Set-Content -LiteralPath ($pair+'.json')
        if((Get-BackupArchive $name) -cne $pair){throw 'Pair path mismatch'}
    }finally{$RecoveryRoot=$savedRoot}
}
Check 'actual local Docker resolver uses one executable' {if((Assert-LocalDocker) -cne $DockerExe){throw 'Docker resolver ambiguity'}}
Check 'JSON error field is not a warning' {Invoke-PrivateTool $pwsh @('-NoProfile','-Command','Write-Output ''{"State":{"Error":""}}''') "$testRun/json.log"}
Check 'default local Docker backing layout verified for dummy-only use' {Assert-DockerStorage -DummyOnly}
Check 'invalid private JSON does not expose content' {
    $bad=Join-Path $testRun 'invalid.json';'{synthetic-sensitive-sentinel'|Set-Content -LiteralPath $bad
    $rejected=$false;try{Read-PrivateJson $bad|Out-Null}catch{$rejected=$true;if($_.Exception.Message -match 'synthetic-sensitive-sentinel'){throw 'Private JSON leaked'}}
    if(!$rejected){throw 'Invalid JSON accepted'}
}
function Recorded-Migrations {
    $list=@();foreach($line in (Get-Content "$PSScriptRoot/../../../docs/MYOON_CHECKOUT_STAGE2_PREDEPLOY_GATES.md")){
        if($line -match '^\|\s+(001|002|003|004|005|006|008|009)\s+\|\s+`([0-9]{14})_[^`]+`\s+\|\s+`([A-F0-9]{64})`'){$list+=@{Version=$matches[2];SHA256=$matches[3]}}
    };return $list
}
Check 'recorded eight migration hashes accepted' {Assert-Migrations @(Recorded-Migrations)}
for($i=0;$i -lt 8;$i++){
    $index=$i;Check "migration checksum tamper $index rejected" {$m=@(Recorded-Migrations);$m[$index].SHA256=('0'*64);Reject {Assert-Migrations $m}}
}
function Valid-HostedInventory {
    $names=@('auth.users','auth.identities','public.profiles','public.customer_carts','public.cart_lines','public.customer_addresses','storage.buckets','storage.objects','supabase_migrations.schema_migrations')
    $stats=@{};foreach($id in $names){$stats[$id]=@{Rows=0;Bytes=0;SHA256=('0'*64)}}
    @{FormatVersion=2;Profile='HOSTED_DEV';Project=$ProjectRef;Metadata=@{
        Migrations=@(Recorded-Migrations);Schemas=@('public','cart_private','address_private','auth','storage','extensions','supabase_migrations','vault');ServerVersion='17.11';ForeignTables=0;LargeObjects=0;VaultRecords=0;Sequences=@();
        Tables=@($names|ForEach-Object {@{Identity=$_;RLS=$true}});Roles=@(@('anon','authenticated','authenticator','service_role','postgres','supabase_admin')|ForEach-Object {,@($_)});Functions=@('synthetic-metadata');Triggers=@('synthetic-metadata');Policies=@('synthetic-metadata');Extensions=@('synthetic-metadata')
    };TableData=$stats;Storage=@()}
}
Check 'hosted inventory validator accepts complete synthetic metadata only' {Assert-SourceInventory (Valid-HostedInventory)}
Check 'missing Auth dependency rejected' {$v=Valid-HostedInventory;$v.Metadata.Tables=@($v.Metadata.Tables|Where-Object {$_.Identity -ne 'auth.identities'});Reject {Assert-SourceInventory $v}}
Check 'missing table fingerprint rejected' {$v=Valid-HostedInventory;$v.TableData.Remove('auth.users');Reject {Assert-SourceInventory $v}}
Check 'missing platform role rejected' {$v=Valid-HostedInventory;$v.Metadata.Roles=@(@('anon'));Reject {Assert-SourceInventory $v}}
Check 'customer RLS disabled rejected' {$v=Valid-HostedInventory;($v.Metadata.Tables|Where-Object {$_.Identity -eq 'public.customer_carts'}).RLS=$false;Reject {Assert-SourceInventory $v}}
Check 'foreign table scope rejected' {$v=Valid-HostedInventory;$v.Metadata.ForeignTables=1;Reject {Assert-SourceInventory $v}}
Check 'Vault scope rejected' {$v=Valid-HostedInventory;$v.Metadata.VaultRecords=1;Reject {Assert-SourceInventory $v}}
Check 'unexpected PostgreSQL version rejected' {$v=Valid-HostedInventory;$v.Metadata.ServerVersion='18.0';Reject {Assert-SourceInventory $v}}
function Storage-Fixture {
    @{Bucket='dummy-bucket';Key='dummy/image.png';Version='synthetic-version';Bytes=1;LocalPath=('storage/'+(Get-CanonicalHash @('dummy-bucket','dummy/image.png')).ToLowerInvariant()+'.bin')}
}
Check 'exact synthetic Storage metadata accepted without downloads' {$v=Valid-HostedInventory;$v.Storage=@((Storage-Fixture));Assert-SourceInventory $v}
Check 'unknown Storage version rejected' {$v=Valid-HostedInventory;$o=Storage-Fixture;$o.Version='';$v.Storage=@($o);Reject {Assert-SourceInventory $v}}
Check 'Storage local path substitution rejected' {$v=Valid-HostedInventory;$o=Storage-Fixture;$o.LocalPath='../secret';$v.Storage=@($o);Reject {Assert-SourceInventory $v}}
Check 'Storage duplicate mapping rejected' {$v=Valid-HostedInventory;$v.Storage=@((Storage-Fixture),(Storage-Fixture));Reject {Assert-SourceInventory $v}}
Check 'approved Supabase CLI v3 resolved and verified' {(Resolve-SupabaseCli)|Out-Null}
Check 'missing Supabase CLI candidates rejected' {Reject {Resolve-SupabaseCli @('C:/nonexistent/supabase.exe')}}
Check 'modified Supabase CLI binary rejected' {Reject {Resolve-SupabaseCli @($pwsh)}}
Check 'large Int64 sequence max_value accepted in synthetic inventory' {
    $v=Valid-HostedInventory
    $v.Metadata.Sequences=@(@{
        Identity='auth.refresh_tokens_id_seq'
        Definition=[ordered]@{
            schemaname='auth'
            sequencename='refresh_tokens_id_seq'
            max_value=[long]9223372036854775807
            min_value=1
            start_value=1
            increment_by=1
            cycle=$false
        }
    })
    $v.TableData['auth.refresh_tokens_id_seq']=@{Rows=0;Bytes=0;SHA256=('0'*64)}
    Assert-SourceInventory $v
}
Check 'canonical hash distinguishes Int64 max_value from truncated float' {
    $hInt64=Get-CanonicalHash @{max_value=[long]9223372036854775807}
    $hFloat=Get-CanonicalHash @{max_value=[double]9223372036854776000}
    if($hInt64 -ceq $hFloat){throw 'Int64 and truncated float must produce distinct canonical hashes'}
}
Check 'canonical hash preserves exact PostgreSQL bigint value' {
    $h1=Get-CanonicalHash @{Definition=@{max_value=[long]9223372036854775807}}
    $h2=Get-CanonicalHash @{Definition=@{max_value=[long]9223372036854775807}}
    if($h1 -cne $h2){throw 'Canonical hash must be deterministic for Int64'}
}
Write-Host "RESULT $script:Passed passed; $script:Failed failed"
if($script:Failed){exit 1}
