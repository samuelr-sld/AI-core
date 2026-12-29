# Looks for secrets in added lines. Prints the file and line, never the value.
#   secret-scan.ps1 [-Staged] [-Base ref] [-All]
# shortcut: a short pattern list. Add gitleaks to CI when a project handles real customer secrets.
param([string]$Base, [switch]$Staged, [switch]$All)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$root = Get-RepoRoot
if (-not $root) { Write-Output 'FAIL secrets: not inside a git repository'; exit 2 }
$rules = [ordered]@{
    'private key'       = '-----BEGIN ([A-Z]+ )*PRIVATE KEY'
    'AWS key'           = '\b(AKIA|ASIA)[0-9A-Z]{16}\b'
    'GitHub token'      = '\b(gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{50,})'
    'Anthropic key'     = '\bsk-ant-[A-Za-z0-9_-]{20,}'
    'OpenAI key'        = '\bsk-(proj-)?[A-Za-z0-9_-]{32,}'
    'Google API key'    = '\bAIza[0-9A-Za-z_-]{35}'
    'Slack token'       = '\bxox[abprs]-[0-9A-Za-z-]{10,}'
    'Stripe live key'   = '\b[sr]k_live_[0-9A-Za-z]{16,}'
    'signed token'      = '\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}'
    'password in a URL' = '\b[a-z][a-z0-9+.-]*://[^\s:/@''"]+:[^\s:/@''"${}<>]{6,}@'
    'assigned secret'   = '(?i)\b[\w-]*(password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|private[_-]?key)\b["'']?\s*[:=]\s*["''][^"''\s]{12,}["'']'
}
$placeholder = '(?i)example|placeholder|changeme|change-me|your[_-]|xxxx|dummy|redacted|\*\*\*|<[^>]+>|\$\{|process\.env|\btest[_-]|[_-]test\b|localhost'
try { $changes = Get-Changes -Root $root -Base $Base -Staged:$Staged -All:$All } catch { Write-Output "FAIL secrets: $_"; exit 2 }
$bad = @()
foreach ($f in $changes) {
    if (-not $f.Deleted -and $f.Path -match '(^|/)\.env(\.(?!example|sample|template)[\w-]+)?$') { $bad += "[env file] $($f.Path)" }
    if ($f.Path -match '^(\.ai-core/)?scripts/secret-scan\.ps1$') { continue } # the pattern list matches itself
    if ($f.Path -match '(^|/)(package-lock\.json|pnpm-lock\.yaml|yarn\.lock)$') { continue }
    foreach ($a in $f.Added) {
        foreach ($k in $rules.Keys) {
            if ($a.Text -match $rules[$k]) {
                if ($k -in @('assigned secret', 'password in a URL') -and $a.Text -match $placeholder) { continue }
                $bad += "[$k] $($f.Path):$($a.Line)"; break
            }
        }
    }
}
if (-not $bad.Count) { Write-Output "PASS secrets: $($changes.Count) files"; exit 0 }
Write-Output "FAIL secrets: $($bad.Count) found. Remove them, and replace any secret that was real"
$bad | Select-Object -First 20 | ForEach-Object { "  $_" }
exit 1
