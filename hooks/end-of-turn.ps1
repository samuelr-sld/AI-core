# Stop and SubagentStop hook. One quiet check for everything changed in the turn,
# so several small tweaks share one check instead of one each.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../scripts/lib/common.ps1"
try {
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), (New-Object System.Text.UTF8Encoding $false))
    $in = $reader.ReadToEnd() | ConvertFrom-Json
    $root = Get-RepoRoot $in.cwd
    if (-not $root -or -not (Test-Path -LiteralPath (Join-Path $root '.ai-core'))) { exit 0 } # only projects that use the core
    & "$PSScriptRoot/../scripts/memory-index.ps1" -Root $root
    if ($in.stop_hook_active) { exit 0 } # it already had one chance to fix this
    if ("$($in.agent_type)" -in @('architect', 'researcher', 'writer', 'reviewer', 'security-auditor', 'accessibility-auditor', 'performance-auditor')) { exit 0 }
    Set-Location -LiteralPath $root
    $out = @(& (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot/../scripts/check.ps1" -Stage tweak)
    if ($LASTEXITCODE -eq 1) {
        [Console]::Error.WriteLine("Fix these before finishing. Change only what they name.`n" + ($out -join "`n"))
        exit 2
    }
} catch { [Console]::Error.WriteLine("ai-core end-of-turn check did not run: $($_.Exception.Message)"); exit 1 }
exit 0
