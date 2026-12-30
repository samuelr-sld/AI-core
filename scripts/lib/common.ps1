# Shared helpers for the core scripts and hooks.
# Runs on Windows PowerShell 5.1 and PowerShell 7. Keep every .ps1 file ASCII:
# 5.1 reads files without a byte order mark as ANSI.

[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$script:OnWindows = ($PSVersionTable.PSVersion.Major -lt 6) -or $IsWindows

# Git writes notes to stderr, which 5.1 turns into errors under 'Stop'.
function Invoke-Git {
    param([string[]]$Arguments, [string]$Root)
    $ErrorActionPreference = 'Continue'
    $all = @('-c', 'core.quotepath=off')
    if ($Root) { $all += @('-C', $Root) }
    $out = & git @all @Arguments 2>$null
    $script:GitExit = $LASTEXITCODE
    return $out
}

function Get-RepoRoot {
    param([string]$From = (Get-Location).Path)
    $dir = $From
    while ($dir) {
        if (Test-Path -LiteralPath (Join-Path $dir '.git')) { return $dir }
        $dir = Split-Path $dir -Parent
    }
    return $null
}

function Read-Text([string]$Path) { [System.IO.File]::ReadAllText($Path) }

function Write-Text([string]$Path, [string]$Text) {
    $dir = Split-Path $Path -Parent
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding $false))
}

function Get-Hash([string]$Text) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { -join ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)) | ForEach-Object { $_.ToString('x2') }) }
    finally { $sha.Dispose() }
}

# The working folder as a git tree, untracked files included, without touching the real index.
function Get-WorkTree {
    param([string]$Root)
    $index = Invoke-Git -Root $Root @('rev-parse', '--git-path', 'index')
    if (-not [System.IO.Path]::IsPathRooted($index)) { $index = Join-Path $Root $index }
    $temp = [System.IO.Path]::GetTempFileName()
    if (Test-Path -LiteralPath $index) { Copy-Item -LiteralPath $index -Destination $temp -Force } else { Remove-Item -LiteralPath $temp }
    $old = $env:GIT_INDEX_FILE
    # Checks take turns here: two of them writing the same git object at once fails on Windows.
    $lock = New-Object System.Threading.Mutex($false, "ai-core-$((Get-Hash $Root.ToLower()).Substring(0, 16))")
    $held = $false
    try {
        try { $held = $lock.WaitOne(60000) } catch [System.Threading.AbandonedMutexException] { $held = $true }
        $env:GIT_INDEX_FILE = $temp
        # Another git program can still get in the way. Retry, and never read a failure as "nothing changed".
        foreach ($try in 1..5) {
            Invoke-Git -Root $Root @('add', '-A') | Out-Null
            if ($script:GitExit -eq 0) { break }
            Start-Sleep -Milliseconds (100 * $try)
        }
        if ($script:GitExit -ne 0) { throw 'git could not read the working folder' }
        $tree = Invoke-Git -Root $Root @('write-tree')
        if ($script:GitExit -ne 0 -or -not $tree) { throw 'git could not read the working folder' }
        return "$tree"
    } finally {
        if ($held) { $lock.ReleaseMutex() }
        $lock.Dispose()
        $env:GIT_INDEX_FILE = $old
        if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Force }
    }
}

# Where the current work started: the given ref, else the start recorded in STATE.md, else HEAD.
function Resolve-Base {
    param([string]$Root, [string]$Base)
    if ($Base) {
        $commit = Invoke-Git -Root $Root @('merge-base', $Base, 'HEAD')
        if ($script:GitExit -ne 0 -or -not $commit) { throw "cannot compare with '$Base'. Fetch the full history first" }
        return "$commit"
    }
    $state = Read-State $Root
    if ($state.Base) {
        Invoke-Git -Root $Root @('cat-file', '-e', $state.Base) | Out-Null
        if ($script:GitExit -eq 0) { return $state.Base }
    }
    $head = Invoke-Git -Root $Root @('rev-parse', '--verify', 'HEAD')
    if ($script:GitExit -eq 0 -and $head) { return "$head" }
    return '4b825dc642cb6eb9a060e54bf8d69288fbee4904' # git's empty tree: a repository with no commits yet
}

# Changed files with their added and removed lines.
function Get-Changes {
    param([string]$Root, [string]$Base, [switch]$Staged, [switch]$All)
    $common = @('--unified=0', '--no-renames', '--no-ext-diff', '--no-color', '--inter-hunk-context=0')
    if ($Staged) { $lines = Invoke-Git -Root $Root (@('diff', '--cached') + $common) }
    else {
        $from = if ($All) { '4b825dc642cb6eb9a060e54bf8d69288fbee4904' } else { Resolve-Base $Root $Base }
        $lines = Invoke-Git -Root $Root (@('diff') + $common + @($from, (Get-WorkTree $Root)))
    }
    if ($script:GitExit -ne 0) { throw 'git diff failed' }
    $files = New-Object System.Collections.ArrayList
    $cur = $null; $header = $false; $new = 0; $old = 0
    foreach ($l in $lines) {
        if ($l.StartsWith('diff --git ')) {
            $header = $true
            $cur = [pscustomobject]@{ Path = ''; Deleted = $false; Added = New-Object System.Collections.ArrayList; Removed = New-Object System.Collections.ArrayList }
            # Binary and empty files have no ---/+++ lines, so take the name from here first.
            if ($l -match '^diff --git a/(.*) b/\1$') { $cur.Path = $Matches[1] }
            [void]$files.Add($cur)
        }
        elseif ($l.StartsWith('@@')) {
            $header = $false
            if ($l -match '^@@ -(\d+)(?:,\d+)? \+(\d+)') { $old = [int]$Matches[1]; $new = [int]$Matches[2] }
        }
        elseif ($header) {
            if ($l.StartsWith('deleted file')) { $cur.Deleted = $true }
            elseif ($l -match '^(?:---|\+\+\+) [ab]/(.*?)\t?$') { $cur.Path = $Matches[1] }
        }
        elseif ($l.StartsWith('+')) { [void]$cur.Added.Add([pscustomobject]@{ Line = $new; Text = $l.Substring(1) }); $new++ }
        elseif ($l.StartsWith('-')) { [void]$cur.Removed.Add([pscustomobject]@{ Line = $old; Text = $l.Substring(1) }); $old++ }
    }
    return , @($files | Where-Object { $_.Path })
}

# ---- kinds of file -------------------------------------------------------

function Test-DocPath([string]$p) { $p -match '\.(md|mdx|txt|rst)$' -or $p -match '(^|/)(LICENSE|NOTICE)' }
function Test-StylePath([string]$p) { $p -match '\.(css|scss|sass|less|pcss)$' }
function Test-UiPath([string]$p) { (Test-StylePath $p) -or $p -match '\.(html?|jsx|tsx|vue|svelte|astro)$' }
function Test-ThemePath([string]$p) { $p -match '(^|/)(tailwind\.config\.\w+|(theme|tokens|design-tokens)(\.\w+)?\.(ts|js|mjs|cjs|json)|DESIGN\.md)$' }
function Test-VisualPath([string]$p) { (Test-UiPath $p) -or (Test-ThemePath $p) }
function Test-TestPath([string]$p) {
    $p -match '(^|/)(tests?|__tests__|__mocks__|e2e|spec|fixtures|cypress|playwright)/' -or
    $p -match '\.(test|spec)\.\w+$' -or $p -match '(^|/)(test_[^/]+|[^/]+_test)\.\w+$' -or
    $p -match '(^|/)(vitest|jest|playwright|cypress)\.config\.\w+$'
}
function Test-GeneratedPath([string]$p) {
    $p -match '(^|/)(node_modules|vendor|dist|build|out|coverage|\.next|third[_-]party)/' -or
    $p -match '(^|/)(package-lock\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?|Cargo\.lock|poetry\.lock|go\.sum)$' -or
    $p -match '\.min\.(js|css)$'
}

# ---- project state -------------------------------------------------------

function Get-StatePath([string]$Root) { Join-Path $Root 'memories/STATE.md' }

function Read-State([string]$Root) {
    $s = @{ Lane = ''; Risk = ''; Feature = ''; Spec = ''; Task = ''; Status = ''; Failures = '0'; FailedOn = ''; Base = ''; Commit = ''; Ship = ''; Log = @() }
    $path = Get-StatePath $Root
    if (-not (Test-Path -LiteralPath $path)) { return $s }
    $inLog = $false; $log = @()
    foreach ($l in ((Read-Text $path) -split "`r?`n")) {
        if ($l -eq '## Log') { $inLog = $true; continue }
        if ($inLog) { if ($l.StartsWith('- ')) { $log += $l.Substring(2) } }
        elseif ($l -match '^(\w+): ?(.*)$' -and $s.ContainsKey($Matches[1])) { $s[$Matches[1]] = $Matches[2].Trim() }
    }
    $s.Log = $log
    return $s
}

function Get-SpecStatus([string]$File) {
    if (-not (Test-Path -LiteralPath $File)) { return '' }
    if ((Read-Text $File) -match '(?m)^Status:[ \t]*(\w+)') { return $Matches[1].ToLower() }
    return ''
}

# The approved wording. Ticking a task off or changing the status is not a change to the spec.
function Get-SpecHash([string]$File) {
    $t = (Read-Text $File).Replace("`r`n", "`n")
    $t = $t -replace '(?m)^Status:.*$', '' -replace '\[[xX]\]', '[ ]'
    return (Get-Hash $t.Trim()).Substring(0, 16)
}

# Empty when the spec is approved and unchanged since, otherwise the reason it is not.
function Get-ApprovalProblem {
    param([string]$Root, [string]$Spec, [string[]]$Log)
    if (-not $Spec) { return 'no approved spec is recorded' }
    $file = Join-Path $Root $Spec
    if (-not (Test-Path -LiteralPath $file)) { return "$Spec does not exist" }
    if ((Get-SpecStatus $file) -notin @('approved', 'built')) { return "$Spec is not approved" }
    $entry = @($Log | Where-Object { $_ -match "approve $([regex]::Escape($Spec)) (\w{16})$" }) | Select-Object -Last 1
    if (-not $entry) { return "$Spec has no recorded approval" }
    if ($entry -notmatch "$(Get-SpecHash $file)$") { return "$Spec changed after it was approved" }
    return ''
}
