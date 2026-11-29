# Behavioral safety checks run only in a new ignored, isolated test workspace.
[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'Ai.Common.ps1')

$sandbox = Assert-AiPath (Join-Path $script:AiRoot ('artifacts/ai-tools-' + [Guid]::NewGuid().ToString('N')))
$sandboxScripts = Join-Path $sandbox 'scripts/ai'
New-Item -ItemType Directory -Path $sandboxScripts -Force | Out-Null
foreach ($file in @('Ai.Common.ps1','Sync-Skills.ps1','skills.json')) {
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination (Join-Path $sandboxScripts $file)
}
$canonical = Join-Path $sandbox '.agents/skills'
New-Item -ItemType Directory -Path $canonical -Force | Out-Null
foreach ($name in @(Get-AiSkillNames)) {
  Copy-Item -LiteralPath (Join-Path $script:AiRoot ".agents/skills/$name") -Destination $canonical -Recurse
}
$sync = Join-Path $sandboxScripts 'Sync-Skills.ps1'
& $sync
& $sync -Check
$manifest = Join-Path $sandbox '.claude/skills/.sync-manifest.json'
$firstManifestHash = (Get-FileHash -LiteralPath $manifest).Hash
& $sync
if ((Get-FileHash -LiteralPath $manifest).Hash -ne $firstManifestHash) { throw 'Idempotent synchronization changed its manifest.' }

$names = @(Get-AiSkillNames)
$source = Join-Path $canonical "$($names[0])/SKILL.md"
[IO.File]::AppendAllText($source, "`nIsolated source-update fixture.`n")
& $sync
$firstMirror = Join-Path $sandbox ".claude/skills/$($names[0])/SKILL.md"
if ((Get-FileHash -LiteralPath $source).Hash -ne (Get-FileHash -LiteralPath $firstMirror).Hash) { throw 'Source update did not synchronize.' }

# Queue an earlier source update, then a later conflicting mirror edit. A full
# preflight must reject the batch before overwriting any generated file.
[IO.File]::AppendAllText($source, "`nSecond isolated source-update fixture.`n")
$dirty = Join-Path $sandbox ".claude/skills/$($names[-1])/SKILL.md"
[IO.File]::AppendAllText($dirty, "`nIsolated manual mirror-edit fixture.`n")
$firstBefore = (Get-FileHash -LiteralPath $firstMirror).Hash
$dirtyBefore = (Get-FileHash -LiteralPath $dirty).Hash
$rejected = $false
try { & $sync } catch {
  if ($_.Exception.Message -notmatch 'Locally edited/untracked mirror') { throw }
  $rejected = $true
}
if (!$rejected -or (Get-FileHash -LiteralPath $firstMirror).Hash -ne $firstBefore -or (Get-FileHash -LiteralPath $dirty).Hash -ne $dirtyBefore) {
  throw 'Synchronization failed to preserve edits atomically during preflight.'
}
$bad = Join-Path $sandbox 'bad-frontmatter.md'
Write-AiUtf8 $bad "---`nname: unsafe-name`ndescription: unquoted out-of-project-format`n---`n"
$rejected = $false
try { Test-AiSkill $bad 'unsafe-name' } catch { $rejected = $true }
if (!$rejected) { throw 'Malformed project frontmatter was accepted.' }
$rejected = $false
try { $null = Assert-AiPath ([IO.Path]::GetFullPath((Join-Path $script:AiRoot '../outside-ai-test.txt'))) } catch { $rejected = $true }
if (!$rejected) { throw 'Out-of-project write target was accepted.' }
Write-Output 'PASS: isolated fresh sync, read-only check, idempotency, source updates, dirty-mirror protection, preflight atomicity, frontmatter rejection and path containment.'
Write-Output "Test fixtures retained under $sandbox (ignored artifacts; no automatic deletion)."
