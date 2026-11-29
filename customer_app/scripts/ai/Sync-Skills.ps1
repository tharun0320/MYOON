[CmdletBinding()]
param([switch]$Check)
. (Join-Path $PSScriptRoot 'Ai.Common.ps1')

$names = @(Get-AiSkillNames)
$sourceRoot = Assert-AiPath (Join-Path $script:AiRoot '.agents/skills')
$mirrorRoot = Assert-AiPath (Join-Path $script:AiRoot '.claude/skills')
$manifestPath = Assert-AiPath (Join-Path $mirrorRoot '.sync-manifest.json')
$prior = $null
if (Test-Path -LiteralPath $manifestPath) {
  $prior = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
  if ($prior.version -ne 1) { throw 'Unsupported mirror manifest version.' }
}
$plans = @()
$hashes = [ordered]@{}
foreach ($name in $names) {
  $skillRoot = Assert-AiPath (Join-Path $sourceRoot $name)
  Test-AiSkill (Join-Path $skillRoot 'SKILL.md') $name
  foreach ($item in Get-ChildItem -LiteralPath $skillRoot -Force -Recurse) {
    $null = Assert-AiPath $item.FullName
    if ($item.PSIsContainer) { continue }
    $relative = $item.FullName.Substring($sourceRoot.Length + 1).Replace('\','/')
    $target = Assert-AiPath (Join-Path $mirrorRoot $relative)
    $sourceHash = (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash
    $hashes[$relative] = $sourceHash
    $copy = $true
    if (Test-Path -LiteralPath $target) {
      if (!(Test-Path -LiteralPath $target -PathType Leaf)) { throw "Mirror is not a file: $target" }
      $mirrorHash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
      if ($mirrorHash -eq $sourceHash) { $copy = $false }
      else {
        $previousHash = $null
        if ($null -ne $prior) {
          $property = $prior.files.PSObject.Properties[$relative]
          if ($null -ne $property) { $previousHash = $property.Value }
        }
        if ($Check) { throw "Skill mirror differs: $relative" }
        if ($mirrorHash -ne $previousHash) {
          throw "Locally edited/untracked mirror: $relative. Review it and reconcile in .agents/skills first; no files were copied."
        }
      }
    } elseif ($Check) { throw "Missing skill mirror: $relative" }
    $plans += [pscustomobject]@{ Source=$item.FullName; Target=$target; Copy=$copy }
  }
}
# Preflight all existing mirrors before writing anything; never remove stale files.
if (Test-Path -LiteralPath $mirrorRoot) {
  foreach ($item in Get-ChildItem -LiteralPath $mirrorRoot -Force -Recurse) {
    $null = Assert-AiPath $item.FullName
    if ($item.PSIsContainer) { continue }
    if ($item.FullName -eq $manifestPath) { continue }
    $relative = $item.FullName.Substring($mirrorRoot.Length + 1).Replace('\','/')
    if (!$hashes.Contains($relative)) { throw "Stale/extra mirror file: $relative. Review/archive it manually; no automatic deletion." }
  }
}
if ($Check) {
  if ($null -eq $prior) { throw 'Missing generated mirror manifest.' }
  if (@($prior.files.PSObject.Properties).Count -ne $hashes.Count) { throw 'Mirror manifest file count differs.' }
  foreach ($relative in $hashes.Keys) {
    $property = $prior.files.PSObject.Properties[$relative]
    if ($null -eq $property -or $property.Value -ne $hashes[$relative]) { throw "Stale mirror manifest: $relative" }
  }
  Write-Output "PASS: $($names.Count) skills and all mirror hashes match (read-only check)."
  return
}
foreach ($plan in $plans) {
  if (!$plan.Copy) { continue }
  $parent = Split-Path -Parent $plan.Target
  if (!(Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
  Copy-Item -LiteralPath $plan.Source -Destination $plan.Target
}
if (!(Test-Path -LiteralPath $mirrorRoot)) { New-Item -ItemType Directory -Path $mirrorRoot -Force | Out-Null }
$json = [ordered]@{ version=1; files=$hashes } | ConvertTo-Json -Depth 5
Write-AiUtf8 $manifestPath ($json + [Environment]::NewLine)
Write-Output "PASS: synchronized $($names.Count) skills; no source files changed or stale files deleted."
