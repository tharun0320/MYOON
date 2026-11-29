[CmdletBinding()]
param([string]$CheckpointPath)
. (Join-Path $PSScriptRoot 'Ai.Common.ps1')

$required = @('README','PROJECT_OVERVIEW','ARCHITECTURE','TECH_STACK','PROJECT_STRUCTURE',
  'FEATURE_STATUS','BUSINESS_RULES','UI_DESIGN_SYSTEM','LOCKED_COMPONENTS',
  'DEVELOPMENT_WORKFLOW','TESTING_STRATEGY','CODE_QUALITY','SECURITY_RULES',
  'BACKEND_INTEGRATION_PLAN','DECISIONS','HANDOFF','CODEX_GUIDE','CLAUDE_GUIDE',
  'WORKING_WITH_BOTH','SKILLS','SYSTEM_VALIDATION')
foreach ($name in $required) {
  $path = Join-Path $script:AiRoot "docs/ai/$name.md"
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing shared doc: $name" }
}
foreach ($rootFile in @('AGENTS.md','CLAUDE.md')) {
  $path = Join-Path $script:AiRoot $rootFile
  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $rootFile" }
  $lines = @(Get-Content -LiteralPath $path)
  if ($lines.Count -gt 100) { throw "$rootFile should stay compact (100-line project limit)." }
  if (($lines -join "`n") -notmatch 'docs/ai/README.md') { throw "$rootFile must reference shared rules." }
}
$claude = [IO.File]::ReadAllText((Join-Path $script:AiRoot 'CLAUDE.md'))
if ($claude -notmatch '(?m)^@docs/ai/README\.md\r?$') { throw 'Claude shared-policy import is missing.' }
$names = @(Get-AiSkillNames)
foreach ($base in @('.agents/skills','.claude/skills')) {
  $root = Assert-AiPath (Join-Path $script:AiRoot $base)
  $actual = @(Get-ChildItem -LiteralPath $root -Directory -Force | Select-Object -ExpandProperty Name)
  if (@(Compare-Object ($names | Sort-Object) ($actual | Sort-Object)).Count -ne 0) { throw "Skill directory inventory differs: $base" }
  foreach ($name in $names) { Test-AiSkill (Join-Path $root "$name/SKILL.md") $name }
}
& (Join-Path $PSScriptRoot 'Sync-Skills.ps1') -Check

$markdown = @((Get-Item -LiteralPath (Join-Path $script:AiRoot 'AGENTS.md')),
  (Get-Item -LiteralPath (Join-Path $script:AiRoot 'CLAUDE.md')))
foreach ($base in @('docs/ai','.agents/skills','.claude/skills')) {
  $markdown += @(Get-ChildItem -LiteralPath (Join-Path $script:AiRoot $base) -Recurse -Force -File -Filter '*.md')
}
$links = 0
foreach ($file in $markdown) {
  $null = Assert-AiPath $file.FullName
  $raw = [IO.File]::ReadAllText($file.FullName)
  foreach ($match in [regex]::Matches($raw, '!?\[[^\]\r\n]*\]\(([^)\r\n]+)\)')) {
    $target = $match.Groups[1].Value.Trim().Trim('<','>')
    if ($target -match '^(https?://|mailto:|#)') { continue }
    $target = [Uri]::UnescapeDataString(($target -split '#',2)[0])
    $resolved = Assert-AiPath ([IO.Path]::GetFullPath((Join-Path $file.DirectoryName $target)))
    if (!(Test-Path -LiteralPath $resolved)) { throw "Broken local link in $($file.Name): $target" }
    $links++
  }
}
Write-Output "PASS: required docs, compact roots, 40 frontmatters and $links existing local links. External URLs/anchors are not fetched by this offline validator."

if ($CheckpointPath) {
  $checkpoint = Assert-AiPath ([IO.Path]::GetFullPath((Join-Path $script:AiRoot $CheckpointPath)))
  $before = @(Get-Content -LiteralPath (Join-Path $checkpoint 'project_hashes.json') -Raw | ConvertFrom-Json)
  foreach ($entry in $before) {
    $path = Assert-AiPath (Join-Path $script:AiRoot $entry.Path)
    if ($entry.Path -eq 'AGENTS.md') { continue }
    if (!(Test-Path -LiteralPath $path -PathType Leaf) -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry.Hash) {
      throw "Pre-existing project file changed or disappeared: $($entry.Path)"
    }
  }
  $original = Join-Path $checkpoint 'AGENTS.md'
  $archived = Join-Path $script:AiRoot 'docs/ai/history/AGENTS.pre-ai-system.2026-10-27.md'
  if ((Get-FileHash -LiteralPath $original).Hash -ne (Get-FileHash -LiteralPath $archived).Hash) { throw 'Original instructions archive differs.' }
  $designBefore = @(Get-Content -LiteralPath (Join-Path $checkpoint 'wn_ui_hashes.json') -Raw | ConvertFrom-Json)
  foreach ($entry in $designBefore) {
    if (!(Test-Path -LiteralPath $entry.Path -PathType Leaf) -or (Get-FileHash -LiteralPath $entry.Path).Hash -ne $entry.Hash) { throw 'WN_UI source changed or disappeared.' }
  }
  $existing = @{}
  foreach ($entry in $before) { $existing[$entry.Path.Replace('\','/')] = $true }
  $all = @(& git -C $script:AiRoot ls-files --cached --others --exclude-standard | Sort-Object -Unique)
  foreach ($file in $all) {
    $normalized = $file.Replace('\','/')
    if (!$existing.ContainsKey($normalized) -and $normalized -notmatch '^(CLAUDE\.md|docs/ai/|\.agents/skills/|\.claude/skills/|scripts/ai/)') { throw "Unexpected new task file: $normalized" }
  }
  $designNow = @(Get-ChildItem 'C:/Users/Tharun/WN_UI' -Force -File -Recurse | Where-Object { $_.FullName -notmatch '[\\/](node_modules|\.git|dist|build)[\\/]' })
  if ($designNow.Count -ne $designBefore.Count) { throw 'WN_UI source inventory changed.' }
  Write-Output "PASS: $($before.Count) pre-existing project files protected (only AGENTS.md updated); original instructions preserved; $($designBefore.Count) WN_UI source files unchanged; task delta is docs/skills/scripts only."
}
