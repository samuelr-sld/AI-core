# Keeps memories/STATE.md: lane, risk, current task, approval and failed attempts.
#   state.ps1 show
#   state.ps1 start   -Lane tweak|chore|small|full -Feature "name" [-Risk HIGH|NORMAL] [-Task file]
#   state.ps1 approve -Spec memories/specs/x.md      (the guard hook asks the developer first)
#   state.ps1 task    -Task memories/briefs/x-01.md  (next brief, attempts back to zero)
#   state.ps1 fail    [-Note "what failed"]          (one failed attempt)
#   state.ps1 reset                                  (attempts back to zero; the guard hook asks first)
#   state.ps1 ship                                   (allow pushing this branch, its pull request and later CI fixes; the guard hook asks first)
#   state.ps1 done
param(
    [Parameter(Position = 0)][ValidateSet('show', 'start', 'approve', 'task', 'fail', 'reset', 'ship', 'done')][string]$Action = 'show',
    [ValidateSet('', 'tweak', 'chore', 'small', 'full')][string]$Lane = '',
    [ValidateSet('', 'HIGH', 'NORMAL')][string]$Risk = '',
    [string]$Feature, [string]$Spec, [string]$Task, [string]$Note
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$root = Get-RepoRoot
if (-not $root) { Write-Output 'FAIL state: not inside a git repository'; exit 2 }
$s = Read-State $root
$now = Get-Date -Format 'yyyy-MM-dd HH:mm'
$MaxFailures = 3

function Clear-Line([string]$t) { ($t -replace '[\r\n]+', ' ').Trim() }
function ConvertTo-RepoPath([string]$p) { ($p -replace '\\', '/') -replace '^\./', '' }

function Save-State {
    $fields = foreach ($k in 'Lane', 'Risk', 'Feature', 'Spec', 'Task', 'Status', 'Failures', 'FailedOn', 'Base', 'Commit', 'Ship') { "${k}: $($s[$k])".TrimEnd() }
    $text = "# State`n`nWritten by scripts/state.ps1. Do not edit by hand.`n`n" + ($fields -join "`n") + "`n`n## Log`n`n"
    if ($s.Log.Count) { $text += (($s.Log | ForEach-Object { "- $_" }) -join "`n") + "`n" }
    Write-Text (Get-StatePath $root) $text
    & "$PSScriptRoot/memory-index.ps1" -Root $root
}

# A worker must never have to guess, so approval checks that every listed brief is complete.
function Get-BriefProblems([string]$specFile) {
    $briefs = @([regex]::Matches((Read-Text $specFile), 'memories/briefs/[\w.\-]+\.md') | ForEach-Object { $_.Value } | Select-Object -Unique)
    if (-not $briefs.Count) { return @('the plan lists no briefs in memories/briefs/') }
    foreach ($b in $briefs) {
        $file = Join-Path $root $b
        if (-not (Test-Path -LiteralPath $file)) { "$b does not exist"; continue }
        $t = (Read-Text $file).Replace("`r`n", "`n")
        if ($t -notmatch '(?m)^Risk:[ \t]*(HIGH|NORMAL)[ \t]*$') { "${b}: Risk must be HIGH or NORMAL" }
        foreach ($h in 'Task', 'Acceptance', 'Files', 'Contract', 'Out of scope') {
            $body = if ($t -match "(?ms)^## $h[ \t]*\n(.*?)(?=^## |\z)") { $Matches[1].Trim() } else { '' }
            if (-not $body) { "${b}: '$h' is empty" }
            elseif ($body -match '(?m)^(- (\[ \] )?)?\[[A-Z][^\]]*\]\s*$') { "${b}: '$h' still has template text" }
        }
    }
}

switch ($Action) {
    'show' {
        if (-not $s.Lane) { Write-Output 'No work in progress.'; exit 0 }
        foreach ($k in 'Lane', 'Risk', 'Feature', 'Spec', 'Task', 'Status', 'Failures', 'Ship') { if ($s[$k]) { Write-Output "${k}: $($s[$k])" } }
        if ($s.Lane -eq 'full') {
            $why = Get-ApprovalProblem $root $s.Spec $s.Log
            Write-Output $(if ($why) { "Approval: no, $why" } else { 'Approval: yes' })
        }
        exit 0
    }
    'start' {
        if (-not $Lane -or -not $Feature) { Write-Output 'FAIL state: start needs -Lane and -Feature'; exit 2 }
        $s.Lane = $Lane; $s.Feature = Clear-Line $Feature
        $s.Risk = if ($Risk) { $Risk } else { 'NORMAL' }
        $s.Spec = ''; $s.Task = ConvertTo-RepoPath $Task; $s.Status = 'in progress'; $s.Failures = '0'; $s.FailedOn = ''; $s.Ship = ''
        $s.Base = Get-WorkTree $root
        $s.Commit = "$(Invoke-Git -Root $root @('rev-parse', '--verify', 'HEAD'))"
        $s.Log += "$now start $Lane $($s.Risk) $($s.Feature)"
        Save-State
        Write-Output "OK state: $Lane lane, risk $($s.Risk), $($s.Feature)"
    }
    'approve' {
        $Spec = ConvertTo-RepoPath $Spec
        $file = Join-Path $root $Spec
        if ($Spec -notmatch '^memories/specs/[\w.\-]+\.md$' -or -not (Test-Path -LiteralPath $file)) { Write-Output 'FAIL state: -Spec must be a file in memories/specs/'; exit 2 }
        if ($s.Lane -ne 'full') { Write-Output 'FAIL state: start the full lane first'; exit 2 }
        $status = Get-SpecStatus $file
        if ($status -ne 'draft') { Write-Output "FAIL state: $Spec must have 'Status: draft', found '$status'"; exit 1 }
        $problems = @(Get-BriefProblems $file)
        if ($problems.Count) { Write-Output 'FAIL state: the plan is not ready to approve'; $problems | ForEach-Object { "  $_" }; exit 1 }
        $text = Read-Text $file
        Write-Text $file ([regex]::Replace($text, '(?m)^Status:[ \t]*\w+', 'Status: approved'))
        if ($text -match '(?m)^Risk:[ \t]*HIGH[ \t\r]*$') { $s.Risk = 'HIGH' }
        $s.Spec = $Spec
        $s.Log += "$now approve $Spec $(Get-SpecHash $file)"
        Save-State
        Write-Output "OK state: $Spec approved, risk $($s.Risk)"
    }
    'task' {
        if (-not $Task) { Write-Output 'FAIL state: task needs -Task'; exit 2 }
        $s.Task = ConvertTo-RepoPath $Task; $s.Failures = '0'; $s.FailedOn = ''; $s.Status = 'in progress'
        $file = Join-Path $root $s.Task
        if ((Test-Path -LiteralPath $file) -and (Read-Text $file) -match '(?m)^Risk:[ \t]*HIGH[ \t\r]*$') { $s.Risk = 'HIGH' }
        $s.Log += "$now task $($s.Task)"
        Save-State
        Write-Output "OK state: task $($s.Task), risk $($s.Risk)"
    }
    'fail' {
        # The same code failing twice is one attempt.
        $tree = Get-WorkTree $root
        $id = (Get-Hash ((Invoke-Git -Root $root @('ls-tree', '-r', $tree) | Where-Object { $_ -notmatch "`tmemories/" }) -join "`n")).Substring(0, 16)
        if ($s.FailedOn -eq $id) { Write-Output "OK state: same code as the last failure, still $($s.Failures) of $MaxFailures"; exit 0 }
        $s.Failures = "$([int]$s.Failures + 1)"; $s.FailedOn = $id
        $s.Log += "$now fail $($s.Failures) $(Clear-Line $Note)".TrimEnd()
        if ([int]$s.Failures -ge $MaxFailures) { $s.Status = 'stopped' }
        Save-State
        if ($s.Status -eq 'stopped') { Write-Output "STOP state: $($s.Failures) failed attempts. Stop editing and report to the developer what was tried and what each attempt showed."; exit 1 }
        Write-Output "OK state: failed attempt $($s.Failures) of $MaxFailures"
    }
    'reset' {
        $s.Failures = '0'; $s.FailedOn = ''; $s.Status = 'in progress'
        $s.Log += "$now reset"
        Save-State
        Write-Output 'OK state: attempts back to zero'
    }
    'ship' {
        $branch = "$(Invoke-Git -Root $root @('branch', '--show-current'))"
        if (-not $branch -or $branch -in @('main', 'master')) { Write-Output 'FAIL state: ship from a branch, not from main'; exit 1 }
        if ($s.Status -ne 'in progress') { Write-Output 'FAIL state: no work in progress to ship'; exit 1 }
        # Fixing CI is a new round, so it gets its own attempts.
        $s.Ship = $branch; $s.Failures = '0'; $s.FailedOn = ''
        $s.Log += "$now ship $branch"
        Save-State
        Write-Output "OK state: $branch may be pushed, with its pull request and CI fixes, until the work is done"
    }
    'done' {
        if ($s.Spec) {
            $file = Join-Path $root $s.Spec
            if ((Get-SpecStatus $file) -eq 'approved') { Write-Text $file ([regex]::Replace((Read-Text $file), '(?m)^Status:[ \t]*\w+', 'Status: built')) }
        }
        $s.Status = 'done'; $s.Ship = ''
        $s.Log += "$now done $($s.Feature)"
        Save-State
        Write-Output "OK state: $($s.Feature) done"
    }
}
exit 0
