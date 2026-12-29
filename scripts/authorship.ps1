# The developer is the only author. Rejects lines that credit an AI tool.
#   authorship.ps1 -MessageFile .git/COMMIT_EDITMSG    one commit message
#   authorship.ps1 -Base origin/main [-TextEnv PR_TEXT] every commit, changed file and the pull request text
param([string]$MessageFile, [string]$Base, [string]$TextEnv)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
# shortcut: matches on names, so a human co-author called Claude is rejected too. Add an allowlist if that ever happens.
$ai = '(claude|anthropic|copilot|chatgpt|openai|gpt-?\d|gemini|codex|cursor|devin|windsurf|antigravity|\bAI\b)'
$credit = "(?i)^\W*(co-?authored-by|signed-off-by|assisted-by|generated-by|co-?developed-by)\s*:.*$ai|\b(generated|created|written|made|built|authored)\s+(with|by|using)\s+\W*$ai|noreply@anthropic\.com|^\s*""(author|contributors)""\s*:.*$ai"
$bad = @()
function Find-Credit([string[]]$lines, [string]$where) {
    foreach ($l in $lines) { if ($l -notmatch '^#' -and $l -match $credit) { $script:bad += "${where}: $($l.Trim())" } }
}
if ($MessageFile) { Find-Credit ((Read-Text (Resolve-Path -LiteralPath $MessageFile).Path) -split "`r?`n") 'message' }
else {
    $root = Get-RepoRoot
    if (-not $root) { Write-Output 'FAIL authorship: not inside a git repository'; exit 2 }
    try { $from = Resolve-Base $root $Base; $changes = Get-Changes -Root $root -Base $Base } catch { Write-Output "FAIL authorship: $_"; exit 2 }
    if ($Base) {
        foreach ($sha in (Invoke-Git -Root $root @('rev-list', "$from..HEAD"))) {
            $id = $sha.Substring(0, 8)
            $who = Invoke-Git -Root $root @('show', '-s', '--format=%an <%ae>%n%cn <%ce>', $sha)
            if ($who -match "(?i)\b(claude|anthropic|copilot|codex|devin)\b") { $bad += "commit ${id}: the author or committer is an AI tool" }
            Find-Credit (Invoke-Git -Root $root @('show', '-s', '--format=%B', $sha)) "commit $id"
        }
    }
    foreach ($f in $changes) {
        # The core's own rules and checks have to name what they reject.
        if ($f.Path -match '^\.ai-core/|(^|/)(authorship\.ps1|core-test\.mjs|LICENSE|NOTICE)' -or (Test-GeneratedPath $f.Path)) { continue }
        Find-Credit @($f.Added | ForEach-Object { $_.Text }) $f.Path
    }
    if ($TextEnv) { Find-Credit ("$([Environment]::GetEnvironmentVariable($TextEnv))" -split "`r?`n") 'pull request' }
}
if (-not $bad.Count) { if (-not $MessageFile) { Write-Output 'PASS authorship' }; exit 0 }
Write-Output 'FAIL authorship: remove the AI credit. The developer is the only author'
$bad | Select-Object -Unique -First 15 | ForEach-Object { "  $_" }
exit 1
