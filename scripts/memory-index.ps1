# Rebuilds memories/INDEX.md: one line per file, so agents open only what they need.
param([string]$Root)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
if (-not $Root) { $Root = Get-RepoRoot }
$dir = Join-Path $Root 'memories'
if (-not (Test-Path -LiteralPath $dir)) { exit 0 }
$out = "# Memory index`n`nWritten by scripts/memory-index.ps1. Read this first, then open only what the task needs.`nCurrent work: [STATE.md](STATE.md)`n"
foreach ($kind in 'specs', 'briefs', 'decisions', 'lessons') {
    $out += "`n## $($kind.Substring(0,1).ToUpper() + $kind.Substring(1))`n`n"
    $folder = Join-Path $dir $kind
    $files = @(); if (Test-Path -LiteralPath $folder) { $files = @(Get-ChildItem -LiteralPath $folder -Filter *.md -File | Sort-Object Name) }
    if (-not $files.Count) { $out += "None yet.`n"; continue }
    foreach ($f in $files) {
        $t = Read-Text $f.FullName
        $title = if ($t -match '(?m)^#[ \t]+(.+?)[ \t\r]*$') { $Matches[1] -replace '^(Spec|Brief|Lesson|ADR-\d+): ', '' } else { $f.BaseName }
        $facts = @()
        foreach ($k in 'Status', 'Risk', 'Area', 'Rule') { if ($t -match "(?m)^${k}:[ \t]*(\S.*?)[ \t\r]*$") { $facts += "$($k.ToLower()) $($Matches[1])" } }
        $out += "- [$title]($kind/$($f.Name))$(if ($facts.Count) { ': ' + ($facts -join '; ') })`n"
    }
}
$path = Join-Path $dir 'INDEX.md'
if (-not (Test-Path -LiteralPath $path) -or (Read-Text $path) -ne $out) { Write-Text $path $out }
exit 0
