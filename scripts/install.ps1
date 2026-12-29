# Links the core into Claude Code. Edits to this repository then take effect in the next session.
#   install.ps1 -DryRun       show what would change
#   install.ps1               install into ~/.claude
#   install.ps1 -Uninstall    take it out again (AI credit stays off)
# Uses folder junctions, which need no admin rights. settings.json is backed up first.
param([string]$ClaudeHome = (Join-Path $HOME '.claude'), [switch]$DryRun, [switch]$Uninstall)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$core = (Resolve-Path "$PSScriptRoot/..").Path
$start = '<!-- ai-core start -->'; $end = '<!-- ai-core end -->'
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { Write-Output 'FAIL install: Node is needed'; exit 1 }

$links = [ordered]@{}
$skills = @(Get-ChildItem -LiteralPath "$core/skills" -Directory)
# A command is a skill that only the developer can start. Linked this way it keeps its short name, /core-review.
$commands = @(Get-ChildItem -LiteralPath "$core/commands" -Directory)
foreach ($s in $skills + $commands) { $links["skills/$($s.Name)"] = $s.FullName }
$links['agents/ai-core'] = Join-Path $core 'agents'

function Get-LinkTarget([string]$p) {
    $i = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
    if ($i -and $i.LinkType) { return "$(@($i.Target)[0])".TrimEnd('\', '/') }
    return ''
}
# Check everything before changing anything.
$clash = @()
foreach ($name in $links.Keys) {
    $at = Join-Path $ClaudeHome $name
    if ((Test-Path -LiteralPath $at) -and (Get-LinkTarget $at) -ne $links[$name].TrimEnd('\', '/')) { $clash += $at }
}
if ($clash.Count -and -not $Uninstall) { Write-Output 'FAIL install: these already exist and are not from this core. Move them first:'; $clash | ForEach-Object { "  $_" }; exit 1 }
$settings = Join-Path $ClaudeHome 'settings.json'
if (Test-Path -LiteralPath $settings) { try { Read-Text $settings | ConvertFrom-Json | Out-Null } catch { Write-Output "FAIL install: $settings is not valid JSON"; exit 1 } }

if ($DryRun) {
    Write-Output "Would $(if ($Uninstall) { 'remove from' } else { 'add to' }) ${ClaudeHome}:"
    Write-Output "  $($skills.Count) skills, $($commands.Count) commands and the agents, as links to $core"
    Write-Output '  CLAUDE.md: one import line. Existing text stays'
    Write-Output '  settings.json: guard, end-of-turn and docs cache hooks, .env read limits, no prompts for the core''s own check scripts, AI credit off. A backup is kept'
    exit 0
}
foreach ($d in 'skills', 'agents', 'memories/lessons') {
    $p = Join-Path $ClaudeHome $d
    if (-not $Uninstall -and -not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
}
foreach ($name in $links.Keys) {
    $at = Join-Path $ClaudeHome $name
    $mine = (Get-LinkTarget $at) -eq $links[$name].TrimEnd('\', '/')
    if ($Uninstall) { if ($mine) { [System.IO.Directory]::Delete($at) } } # removes the link, never what it points to
    elseif (-not $mine) { New-Item -ItemType $(if ($script:OnWindows) { 'Junction' } else { 'SymbolicLink' }) -Path $at -Target $links[$name] | Out-Null }
}
$md = Join-Path $ClaudeHome 'CLAUDE.md'
$text = if (Test-Path -LiteralPath $md) { Read-Text $md } else { '' }
$text = [regex]::Replace($text, "(?s)\r?\n?$([regex]::Escape($start)).*?$([regex]::Escape($end))\r?\n?", '')
if (-not $Uninstall) { $text = $text.TrimEnd() + $(if ($text.Trim()) { "`n`n" } else { '' }) + "$start`n@$($core -replace '\\', '/')/CLAUDE.md`n$end`n" }
if ($text.Trim()) { Write-Text $md $text } elseif (Test-Path -LiteralPath $md) { Remove-Item -LiteralPath $md -Confirm:$false }

if (Test-Path -LiteralPath $settings) { Copy-Item -LiteralPath $settings -Destination "$settings.ai-core-backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')" }
if (-not $Uninstall -or (Test-Path -LiteralPath $settings)) {
    & node "$PSScriptRoot/merge-settings.mjs" $(if ($Uninstall) { 'remove' } else { 'add' }) $settings $core
    if ($LASTEXITCODE -ne 0) { Write-Output 'FAIL install: settings.json was not updated'; exit 1 }
}
if ($Uninstall) { Write-Output "OK install: removed from $ClaudeHome"; exit 0 }
Write-Output "OK install: $($skills.Count) skills, $($commands.Count) commands, agents, hooks and rules linked into $ClaudeHome"
Write-Output '  start a session with: claude --agent orchestrator'
exit 0
