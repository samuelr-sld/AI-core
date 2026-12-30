# PreToolUse hook for Bash, PowerShell, Edit, Write, NotebookEdit and Agent.
# Stops risky calls before they run, and keeps each agent inside the files it may write.
#   deny: never allowed      ask: the developer decides in the permission prompt
# shortcut: shell commands are matched as text, so a determined command can hide its meaning.
# It catches what agents actually do. CI and branch protection are the backstop.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../scripts/lib/common.ps1"

function Write-Decision([string]$decision, [string]$reason) {
    @{ hookSpecificOutput = @{ hookEventName = 'PreToolUse'; permissionDecision = $decision; permissionDecisionReason = "ai-core: $reason" } } | ConvertTo-Json -Compress -Depth 4
    exit 0
}
function Deny([string]$why) { Write-Decision 'deny' $why }
function Ask([string]$why) { Write-Decision 'ask' $why }

try {
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), (New-Object System.Text.UTF8Encoding $false))
    $in = $reader.ReadToEnd() | ConvertFrom-Json
    $tool = $in.tool_name; $ti = $in.tool_input
    $agent = "$($in.agent_type)"
    $isSub = [bool]$in.agent_id
    $root = Get-RepoRoot $in.cwd
    if (-not $root) { $root = $in.cwd }
    $state = Read-State $root
    $stateCmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + ((Resolve-Path "$PSScriptRoot/../scripts/state.ps1").Path -replace '\\', '/') + '"'

    $readOnly = @('reviewer', 'security-auditor', 'accessibility-auditor', 'performance-auditor')
    $workers = @('frontend', 'backend', 'fixer')

    # Why this agent may not touch code right now. Empty when it may.
    function Get-WorkProblem {
        if ([int]$state.Failures -ge 3) { return 'three attempts failed on this task. Stop, report what was tried, and wait for the developer' }
        if ($agent -in $workers) {
            if ($state.Status -eq 'done' -or -not $state.Lane) { return "no work is started. The orchestrator runs: $stateCmd start -Lane small|full -Feature ""name""" }
            $ciFix = $agent -eq 'fixer' -and $state.Ship # a failed check may need more than the lane allowed
            if ($state.Lane -eq 'tweak' -and -not $ciFix) { return 'visual tweaks are made by the orchestrator. For more than that, start the small lane' }
            if ($state.Lane -eq 'chore' -and -not $ciFix) { return 'chores go to the runner. For more than that, start the small lane' }
            if ($state.Lane -eq 'full') { $why = Get-ApprovalProblem $root $state.Spec $state.Log; if ($why) { return "the plan is not approved: $why" } }
        }
        return ''
    }

    if ($tool -eq 'Agent' -or $tool -eq 'Task') {
        # Edits before approval are blocked below, so the frontend agent can still study design references while planning.
        if ($ti.subagent_type -in $workers -and [int]$state.Failures -ge 3) { Deny (Get-WorkProblem) }
        exit 0
    }

    # ---- shell ----------------------------------------------------------
    if ($tool -in @('Bash', 'PowerShell')) {
        $cmd = "$($ti.command)"
        # The agents that only read get a short list of commands, one at a time.
        if ($agent -in ($readOnly + 'architect')) {
            $plain = $cmd -notmatch '[;&|<>`\r\n]|\$\('
            $git = '^\s*git\s+(diff|log|show|status|blame|rev-parse|ls-files|branch\s+--show-current)(\s|$)'
            if ($plain -and $cmd -match $git -and $cmd -notmatch '--output|--ext-diff|--textconv|\s-O') { exit 0 }
            if ($plain -and $cmd -match '^\s*(powershell|pwsh)(\.exe)?\s+-NoProfile\s+(-ExecutionPolicy\s+Bypass\s+)?-File\s+"?[^"]*/(lane-check|house-style|secret-scan)\.ps1"?(\s+-(Base\s+[\w./-]+|All|Staged|TextOnly))*\s*$') { exit 0 }
            if ($agent -eq 'architect' -and $plain -and $cmd -match '/state\.ps1"?\s+show\s*$') { exit 0 }
            if ($agent -eq 'accessibility-auditor' -and $plain -and $cmd -match '/audit-a11y\.ps1"?\s+(url|file)\s') { exit 0 }
            Deny "$agent only reads. Allowed: single git diff, log, show, status or blame commands, and the check scripts"
        }
        $bare = [regex]::Replace($cmd, '"[^"]*"|''[^'']*''', 'Q') # commands only, without quoted text

        if ($cmd -match '\bgit\b[^;&|]*\s--no-verify\b|\bgit\s+commit\b[^;&|]*\s-\w*n\w*\s' -and $bare -match '--no-verify|\bcommit\b[^;&|]*\s-\w*n\w*(\s|$)') { Deny 'commit hooks are never skipped. Fix what they report' }
        if ($cmd -match '\bgit\b' -and $cmd -match '(?i)co-?authored-by:[^\n]*(claude|anthropic|copilot|codex|gemini)|generated (with|by) \W*(claude|anthropic)|noreply@anthropic\.com') { Deny 'the developer is the only author. Remove the AI credit from the message' }
        $branch = ''; $head = Join-Path $root '.git/HEAD'
        if ((Test-Path -LiteralPath $head -PathType Leaf) -and (Read-Text $head) -match 'refs/heads/(.+)') { $branch = $Matches[1].Trim() }
        # The developer approved this branch once, through state.ps1 ship. Only the plainest commands count.
        $shipped = -not $isSub -and $branch -and $state.Ship -ceq $branch -and $branch -notin @('main', 'master') -and $state.Status -eq 'in progress' -and [int]$state.Failures -lt 3
        if ($bare -match '\bgit\b[^;&|]*\spush\b') {
            $push = [regex]::Match($cmd, '\bpush\b[^;&|\r\n]*').Value
            $named = $push -match '(^|[\s:/+"''])(main|master)(?=$|[\s"''])'
            $bareRef = ($push -replace '\s-\S+', '' -split '\s+' | Where-Object { $_ }).Count -le 2
            if ($named -or ($branch -in @('main', 'master') -and $bareRef)) { Deny 'agents never push to main. Push a branch after the developer approves' }
            if ($push -match '\s(--force|-\w*f\w*)(\s|$)') { Deny 'no force push' }
            if (-not ($shipped -and $cmd -cmatch "^\s*git push( -u| --set-upstream)? origin $([regex]::Escape($branch))\s*$")) { Ask "push to a remote? $cmd" }
        }
        $ownPr = $shipped -and $bare -cmatch '^\s*gh pr create( --(base|title|body|draft|fill)( (Q|[\w./-]+))?)*\s*$' -and $cmd -notmatch '[`$\\]'
        if (-not $ownPr -and $bare -match '\bgh\s+(pr\s+(create|merge|comment|review|close)|release|repo\s+(create|delete|edit)|issue\s+(create|comment))|\b(npm|pnpm|yarn)\s+publish\b') { Ask "this publishes outside this machine: $cmd" }
        if ($cmd -match '/?state\.ps1["'']?\s+(-Action[\s:]+)?["'']?(approve|reset|ship)\b') {
            if ($isSub) { Deny 'only the developer approves a plan, a push or more attempts, through the orchestrator' }
            Ask $(if ($cmd -match '\bapprove\b') { "approve this spec and its plan? $cmd" } elseif ($cmd -match '\bship\b') { "push branch $branch, open its pull request, and push later CI fixes to it without asking again? Merging still asks" } else { 'allow more attempts on this task?' })
        }
        if ($bare -match '\bgit\s+config\b[^;&|]*core\.hooksPath' -or $cmd -match '\bgit\s+config\b[^;&|]*hooksPath') { Ask "this changes the commit hooks: $cmd" }

        $build = '(\./)?([\w.-]+/)*(node_modules|dist|build|out|coverage|\.next|\.turbo|\.vite|\.cache)/?'
        $rm = [regex]::Matches($cmd, '(?i)(?<![\w-])(rm\s+(-\w+\s+)*-\w*r\w*|Remove-Item\b(?=[^;|&]*-Rec)|rmdir\s+/s|rd\s+/s|del\s+/s)[^;&|\r\n]*')
        foreach ($m in $rm) {
            $targets = $m.Value -replace '(?i)^(rm|Remove-Item|rmdir|rd|del)\b', '' -replace '(?i)\s-(Path|LiteralPath)\b', '' -replace '\s[-/]\S+', '' -replace '["'']', ''
            $targets = @(($targets -replace '\\', '/') -split '[\s,]+' | Where-Object { $_ })
            if (-not $targets.Count -or @($targets | Where-Object { $_ -notmatch "^$build$" -or $_ -match '\.\.' }).Count) { Ask "delete a folder? $($m.Value.Trim())" }
        }
        if ($bare -match '(?i)\bgit\s+(reset\s+--hard|clean\s+-\w*[fdx]|checkout\s+(-f\b|--(\s|$)|\.)|restore\b(?!\s+--staged)|branch\s+-D|stash\s+(drop|clear)|rebase|filter-branch|filter-repo)|\bgit\s+commit\b[^;&|]*--amend') { Ask "this can discard work or rewrite history: $cmd" }
        if ($cmd -match '(?i)\b(DROP|TRUNCATE)\s+(TABLE|DATABASE|SCHEMA)\b|\bdropDatabase\b|\bprisma\s+(migrate\s+reset|db\s+push[^;&|]*--(force-reset|accept-data-loss))|\bfirebase\s+[^;&|]*(delete|deploy)') { Ask "this can delete or change stored data: $cmd" }
        if ($bare -match '(?i)\b(mkfs|diskpart|Format-Volume|Clear-Disk)\b|\bdd\s+if=') { Deny 'disk commands are never run by an agent' }
        if ($cmd -match '(^|[\s/\\"''=<])\.env(\.(?!example|sample|template)\w+)?(?=$|[\s"'';|&)])' -and $cmd -notmatch '(>>?\s*["'']?\S*\.gitignore|\bgit\s+(check-ignore|ls-files))') { Ask "this touches a .env file: $cmd" }

        # Writing files from the shell would step around the limits below.
        $limited = $agent -in @('orchestrator', 'tester') -or ($agent -eq 'runner' -and $state.Lane -ne 'chore') -or ($agent -in $workers -and (Get-WorkProblem))
        if ($limited) {
            $flat = $bare -replace '\d?>{1,2}\s*(/dev/null|\$null|&\d)|&>\s*/dev/null|[-=]>', ''
            if ($flat -match '(^|[^<>])>{1,2}|(?i)\bsed\s+(-\w+\s+)*-i|\btee\b|\b(Set|Add)-Content\b|\bOut-File\b|\b(Copy|Move|New|Rename)-Item\b|(^|[;&|]\s*)(cp|mv|touch|install|truncate)\s|\bgit\s+apply\b|\bpatch\s+-') {
                Deny "$agent does not change files from the shell. Use Edit or Write, so the write limits apply"
            }
        }
        exit 0
    }

    # ---- edits ----------------------------------------------------------
    $target = if ($ti.file_path) { $ti.file_path } else { $ti.notebook_path }
    if (-not $target) { exit 0 }
    if (-not [System.IO.Path]::IsPathRooted($target)) { $target = Join-Path $in.cwd $target }
    if ($target -match '^/([a-zA-Z])/') { $target = $target -replace '^/([a-zA-Z])/', '$1:/' }
    $full = [System.IO.Path]::GetFullPath($target) -replace '\\', '/'
    $base = ([System.IO.Path]::GetFullPath($root) -replace '\\', '/').TrimEnd('/')
    $inside = $full.StartsWith("$base/", [System.StringComparison]::OrdinalIgnoreCase)
    $path = if ($inside) { $full.Substring($base.Length + 1) } else { $full }

    # What the file will hold after this call.
    $before = if (Test-Path -LiteralPath $full -PathType Leaf) { (Read-Text $full).Replace("`r`n", "`n") } else { '' }
    $after = $null
    if ($tool -eq 'Write') { $after = "$($ti.content)".Replace("`r`n", "`n") }
    elseif ($tool -eq 'Edit') {
        $o = "$($ti.old_string)".Replace("`r`n", "`n"); $w = "$($ti.new_string)".Replace("`r`n", "`n")
        if (-not $o) { $after = $w + $before }
        elseif ($ti.replace_all) { $after = $before.Replace($o, $w) }
        else { $i = $before.IndexOf($o, [System.StringComparison]::Ordinal); $after = if ($i -ge 0) { $before.Substring(0, $i) + $w + $before.Substring($i + $o.Length) } else { $before } }
    }

    if ($path -match '(^|/)\.env(\.(?!example|sample|template)[\w-]+)?$') { Ask "edit the environment file $path?" }
    if ($inside) {
        if ($path -match '(?i)^memories/(STATE|INDEX)\.md$') { Deny "$path is written by scripts. Use: $stateCmd" }
        if ($path -match '(?i)^memories/specs/[^/]+\.md$') {
            $was = if ($before -match '(?m)^Status:[ \t]*(\w+)') { $Matches[1].ToLower() } else { '' }
            $new = if ("$after" -match '(?m)^Status:[ \t]*(\w+)') { $Matches[1].ToLower() } else { '' }
            if ($new -in @('approved', 'built') -and $was -ne $new) { Deny 'only the developer approves a spec, through state.ps1 approve' }
            $norm = { param($t) ("$t" -replace '\[[xX]\]', '[ ]').Trim() }
            if ($was -in @('approved', 'built') -and (& $norm $before) -cne (& $norm $after) -and -not ($was -eq 'built' -and $new -eq 'replaced')) { Deny 'an approved spec is not edited. Write a follow-up spec in memories/specs/ and get it approved' }
        }
    }

    # Who may write where.
    $isMemory = $inside -and $path -match '(?i)^memories/'
    if ($agent -in $readOnly) { Deny "$agent is read-only. Return the finding in the report" }
    if ($agent -eq 'architect' -and -not ($isMemory -or ($inside -and $path -match '^(DESIGN|CONSTRAINTS)\.md$'))) { Deny 'the architect writes only in memories/, DESIGN.md and CONSTRAINTS.md' }
    if ($agent -eq 'researcher' -and -not ($inside -and $path -match '(?i)^memories/research/[^/]+\.md$')) { Deny 'the researcher writes only in memories/research/' }
    if ($agent -eq 'writer' -and -not ($inside -and $path -match '(?i)^(memories/specs/[^/]+|docs/.+)\.md$')) { Deny 'the writer writes only specs in memories/specs/ and Markdown in docs/' }
    if ($agent -eq 'orchestrator' -and -not $isMemory) {
        $lessons = $full -match '(?i)/\.claude/memories/lessons/[^/]+\.md$'
        if (-not $lessons) {
            if ($state.Lane -ne 'tweak' -or $state.Status -eq 'done') {
                $ready = $state.Status -ne 'done' -and ($state.Lane -eq 'small' -or ($state.Lane -eq 'full' -and -not (Get-ApprovalProblem $root $state.Spec $state.Log)))
                $first = if ($ready) { 'now' } else { "after: $stateCmd start -Lane small -Feature ""name""" }
                Deny "the orchestrator does not make this edit itself. Send a small change to the fixer $first. Complex or high-risk work takes the full lane"
            }
            if (-not $inside -or -not (Test-VisualPath $path)) { Deny "$path is not a style or interface file. Start the small lane and send it to the fixer" }
            $why = Get-WorkProblem; if ($why) { Deny $why }
        }
    }
    if ($agent -eq 'tester' -and -not ($inside -and (Test-TestPath $path))) { Deny 'the tester changes tests only. Report the problem so a worker can fix the code' }
    if ($agent -eq 'runner' -and ($state.Lane -ne 'chore' -or $state.Status -eq 'done')) { Deny 'the runner edits only in the chore lane' }
    if ($agent -in $workers) {
        if ($path -match '(?i)^memories/(specs|briefs)/') {
            $tick = { param($t) ("$t" -replace '\[[xX]\]', '[ ]').Trim() }
            if ((& $tick $before) -cne (& $tick $after)) { Deny 'workers do not change specs or briefs. Report the problem instead' }
        }
        $why = Get-WorkProblem; if ($why -and -not $isMemory -and -not ($agent -eq 'frontend' -and $path -eq 'DESIGN.md' -and [int]$state.Failures -lt 3)) { Deny $why }
    }

    if ($inside -and $path -match '(?i)^(\.ai-core/(?!\.cache/)|\.claude/settings|\.git/|\.githooks/|\.husky/)') { Ask "this changes the guardrails: $path" }

    # Code between simplify-ignore markers stays as it is unless the developer says otherwise.
    if ($before -match 'simplify-ignore-start' -and $null -ne $after) {
        $blocks = { param($t) @([regex]::Matches($t, '(?s)simplify-ignore-start.*?simplify-ignore-end') | ForEach-Object { $_.Value }) }
        $now = & $blocks $after
        foreach ($b in (& $blocks $before)) { if ($now -cnotcontains $b) { Ask "this changes protected code (simplify-ignore) in $path" } }
    }
    exit 0
} catch {
    # A broken guard must not wave things through.
    Ask "the guard hook failed ($($_.Exception.Message)). Allow this call?"
}
