# Shared helpers; dot-source from the scripts in this directory.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:AiRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$script:AiScriptDir = $PSScriptRoot

function Assert-AiPath([string]$Path) {
  $full = [IO.Path]::GetFullPath($Path)
  $prefix = $script:AiRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
  if (!$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'AI helper target must stay inside this project.'
  }
  $cursor = $full
  while ($cursor.Length -ge $script:AiRoot.Length) {
    if (Test-Path -LiteralPath $cursor) {
      if (((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
        throw "Refusing a symbolic link or junction: $cursor"
      }
    }
    if ($cursor -eq $script:AiRoot) { break }
    $cursor = Split-Path -Parent $cursor
  }
  return $full
}

function Get-AiSkillNames {
  $names = [string[]](Get-Content -LiteralPath (Join-Path $script:AiScriptDir 'skills.json') -Raw | ConvertFrom-Json)
  if ($names.Count -ne 20 -or @($names | Sort-Object -Unique).Count -ne 20) {
    throw 'Expected 20 distinct project skill names in skills.json.'
  }
  foreach ($name in $names) {
    if ($name -isnot [string] -or $name.Length -gt 64 -or $name -notmatch '^[a-z0-9]+(-[a-z0-9]+)*$') {
      throw 'Invalid skill manifest name.'
    }
  }
  return $names
}

function Test-AiSkill([string]$Path, [string]$ExpectedName) {
  $null = Assert-AiPath $Path
  if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing skill: $Path" }
  $raw = [IO.File]::ReadAllText($Path)
  # Deliberately validate the common YAML subset this project writes. No optional
  # agent-specific metadata or YAML module/global package is needed.
  $match = [regex]::Match($raw, '\A---\r?\nname: ([a-z0-9]+(?:-[a-z0-9]+)*)\r?\ndescription: ("[^\r\n]+")\r?\n---(?:\r?\n|$)')
  if (!$match.Success -or $match.Groups[1].Value -cne $ExpectedName) {
    throw "Invalid frontmatter or name mismatch: $Path"
  }
  $description = ConvertFrom-Json -InputObject $match.Groups[2].Value
  if ($description -isnot [string] -or [string]::IsNullOrWhiteSpace($description) -or $description.Length -gt 1024 -or $description -match '[<>]') {
    throw "Invalid description: $Path"
  }
  foreach ($heading in @('When to use','Required context','Workflow','Relevant files','Constraints','Verification','Deliverables','Common mistakes')) {
    if ($raw -notmatch ('(?m)^## ' + [regex]::Escape($heading) + '\r?$')) {
      throw "Missing $heading section in $Path"
    }
  }
}

function Write-AiUtf8([string]$Path, [string]$Text) {
  $null = Assert-AiPath $Path
  [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
