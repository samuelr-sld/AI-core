# Sets a project up to use the core. Never overwrites a file the project already has.
#   new-project.ps1 -Path C:\work\my-app            set up
#   new-project.ps1 -Path C:\work\my-app -Update    refresh the copied scripts only
# The scripts are copied in because CI and commit hooks must work without the core installed.
param([Parameter(Mandatory)][string]$Path, [switch]$Update)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$core = (Resolve-Path "$PSScriptRoot/..").Path
$project = (Resolve-Path -LiteralPath $Path).Path
if (-not (Test-Path -LiteralPath (Join-Path $project '.git'))) { Write-Output "FAIL new-project: $project is not the top of a git repository. Run git init there first"; exit 1 }
$ai = Join-Path $project '.ai-core'

function Copy-Script([string]$from, [string]$to) {
    $dir = Split-Path $to -Parent
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Copy-Item -LiteralPath $from -Destination $to -Force
}
foreach ($f in 'state', 'memory-index', 'lane-check', 'house-style', 'secret-scan', 'authorship', 'check', 'ci') { Copy-Script "$core/scripts/$f.ps1" "$ai/scripts/$f.ps1" }
Copy-Script "$core/scripts/lib/common.ps1" "$ai/scripts/lib/common.ps1"
Copy-Script "$core/scripts/floor-guard.mjs" "$ai/scripts/floor-guard.mjs"
foreach ($h in 'pre-commit', 'commit-msg') { Copy-Script "$core/templates/githooks/$h" "$ai/githooks/$h" }
Write-Text "$ai/.gitignore" ".cache/`n"
# Shell hooks break with Windows line endings.
Write-Text "$ai/.gitattributes" "* text eol=lf`n"
if ($Update) { Write-Output "OK new-project: scripts refreshed in $project"; exit 0 }

$made = @(); $kept = @()
function Add-File([string]$template, [string]$name) {
    $to = Join-Path $project $name
    if (Test-Path -LiteralPath $to) { $script:kept += $name; return }
    Write-Text $to (Read-Text "$core/templates/$template"); $script:made += $name
}
Add-File 'CONSTRAINTS.md' 'CONSTRAINTS.md'
Add-File 'checks.json' '.ai-core/checks.json'
Add-File 'ci.yml' '.github/workflows/checks.yml'
Add-File 'project-CLAUDE.md' 'CLAUDE.md'
foreach ($t in 'spec', 'brief', 'lesson', 'decision', 'DESIGN') { Copy-Script "$core/templates/$t.md" "$ai/templates/$t.md" }
foreach ($d in 'specs', 'briefs', 'decisions', 'lessons') {
    $keep = Join-Path $project "memories/$d/.gitkeep"
    if (-not (Test-Path -LiteralPath (Split-Path $keep -Parent))) { Write-Text $keep ''; $made += "memories/$d/" }
}
& "$PSScriptRoot/memory-index.ps1" -Root $project

$hooks = Invoke-Git -Root $project @('config', '--get', 'core.hooksPath')
$own = @(Get-ChildItem -LiteralPath (Join-Path $project '.git') -Filter hooks -Directory -ErrorAction SilentlyContinue | Get-ChildItem -File | Where-Object { $_.Extension -ne '.sample' })
if ($hooks -eq '.ai-core/githooks') { }
elseif ($hooks -or $own.Count) { Write-Output "LOOK new-project: this project already has commit hooks ($(if ($hooks) { $hooks } else { '.git/hooks' })). They were left alone. Call .ai-core/githooks/pre-commit and commit-msg from them" }
else {
    Invoke-Git -Root $project @('config', 'core.hooksPath', '.ai-core/githooks') | Out-Null
    if (-not $script:OnWindows) { & chmod +x "$ai/githooks/pre-commit" "$ai/githooks/commit-msg" }
    $made += 'commit hooks'
}
Write-Output "OK new-project: $project"
if ($made.Count) { Write-Output "  added: $($made -join ', ')" }
if ($kept.Count) { Write-Output "  left alone: $($kept -join ', ')" }
if ($kept -contains 'CLAUDE.md') { Write-Output '  add to its CLAUDE.md: Read memories/INDEX.md first. Read CONSTRAINTS.md before writing code. Do not weaken it to make a change pass.' }
Write-Output "  next: start Claude Code in the project with: claude --agent orchestrator"
exit 0
