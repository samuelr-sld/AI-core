# One script picks and runs the checks. One line on a pass, only the relevant errors on a failure.
#   check.ps1 -Stage quick   lane, house style, format and lint on the changed files
#   check.ps1 -Stage task    the above, plus types, related tests and the floor
#   check.ps1 -Stage full    everything once, before review or merge
#   -Record                  count a failure as one attempt in memories/STATE.md (the tester and the fixer use this)
#   -Base ref -Ci            compare with a branch, as CI does
# A check that passed does not run again until the code it covers changes.
# Commands come from .ai-core/checks.json, or are detected from package.json and pyproject.toml.
param(
    [ValidateSet('quick', 'task', 'full')][string]$Stage = 'task',
    [string]$Base, [switch]$Ci, [switch]$Record, [switch]$Force
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$root = Get-RepoRoot
if (-not $root) { Write-Output 'FAIL check: not inside a git repository'; exit 2 }
Set-Location -LiteralPath $root
$shell = (Get-Process -Id $PID).Path

function Get-Commands {
    $c = @{}
    $pkgFile = Join-Path $root 'package.json'
    if (Test-Path -LiteralPath $pkgFile) {
        $pkg = Read-Text $pkgFile | ConvertFrom-Json
        $deps = @(); foreach ($d in $pkg.dependencies, $pkg.devDependencies) { if ($d) { $deps += $d.PSObject.Properties.Name } }
        $scripts = @{}; if ($pkg.scripts) { foreach ($x in $pkg.scripts.PSObject.Properties) { $scripts[$x.Name] = $x.Value } }
        $pm = if (Test-Path "$root/pnpm-lock.yaml") { 'pnpm' } elseif (Test-Path "$root/yarn.lock") { 'yarn' } else { 'npm' }
        if ($deps -contains 'prettier') { $c.format = 'npx --no-install prettier --check --ignore-unknown {files}' }
        if ($deps -contains '@biomejs/biome') { $c.lint = 'npx --no-install biome check --no-errors-on-unmatched {files}' }
        elseif ($deps -contains 'eslint') { $c.lint = 'npx --no-install eslint {code}' }
        if ($scripts['typecheck']) { $c.types = "$pm run typecheck" }
        elseif ($deps -contains 'typescript' -and (Test-Path "$root/tsconfig.json")) { $c.types = 'npx --no-install tsc --noEmit' }
        if ($scripts['test'] -and $scripts['test'] -notmatch 'no test specified') { $c.test = "$pm run test" }
        if ($deps -contains 'vitest') { $c.related = 'npx --no-install vitest related --run --passWithNoTests {code}' }
        elseif ($deps -contains 'jest') { $c.related = 'npx --no-install jest --passWithNoTests --findRelatedTests {code}' }
        elseif ($c.test) { $c.related = $c.test }
        if ($scripts['build']) { $c.build = "$pm run build" }
    }
    elseif (Test-Path "$root/pyproject.toml") {
        $py = Read-Text "$root/pyproject.toml"
        if ($py -match 'ruff') { $c.lint = 'python -m ruff check {py}'; $c.format = 'python -m ruff format --check {py}' }
        if ($py -match 'mypy') { $c.types = 'python -m mypy .' }
        if ($py -match 'pytest') { $c.test = 'python -m pytest -q'; $c.related = $c.test }
    }
    $own = Join-Path $root '.ai-core/checks.json'
    if (Test-Path -LiteralPath $own) {
        foreach ($x in (Read-Text $own | ConvertFrom-Json).PSObject.Properties) { if ($null -ne $x.Value) { $c[$x.Name] = $x.Value } }
    }
    return $c
}

function Select-Errors([string[]]$lines) {
    $clean = @($lines | ForEach-Object { "$_" -replace "$([char]27)\[[0-9;]*[A-Za-z]", '' } | Where-Object { $_.Trim() })
    $hits = @($clean | Where-Object { $_ -match '(?i)error|fail|expected|received|assert|not found|cannot|:\d+:\d+|^\s*[x>]\s' -or $_ -match "[$([char]0x2716)$([char]0x00D7)$([char]0x2715)]" })
    if ($hits.Count -lt 3) { return $clean | Select-Object -Last 20 }
    return $hits | Select-Object -First 25
}

try { $tree = Get-WorkTree $root; $changes = Get-Changes -Root $root -Base $Base } catch { Write-Output "FAIL check: $_"; exit 2 }
$mine = @($changes | Where-Object { $_.Path -notmatch '^(memories|\.ai-core)/' -and -not (Test-GeneratedPath $_.Path) })
$live = @($mine | Where-Object { -not $_.Deleted } | ForEach-Object { $_.Path })
$strange = @($live | Where-Object { $_ -match '["`$%!]' })
if ($strange.Count) { Write-Output "FAIL check: file names with shell characters, rename them: $($strange -join ', ')"; exit 1 }

# What each check depends on: file checks on those files, the rest on every file outside memories/.
$listing = @(Invoke-Git -Root $root @('ls-tree', '-r', $tree) | Where-Object { $_ -notmatch "`tmemories/" })
$allKey = Get-Hash ($listing -join "`n")
function Get-FilesKey([string[]]$paths) {
    $set = @{}; foreach ($p in $paths) { $set[$p] = $true }
    return Get-Hash ((@($listing | Where-Object { $set[($_ -split "`t", 2)[1]] }) + @($listing | Where-Object { $_ -match "`t[^/]*(package\.json|config\.\w+|rc(\.\w+)?|checks\.json|pyproject\.toml)$" })) -join "`n")
}
$cacheFile = Join-Path $root '.ai-core/.cache/passed.txt'
$cache = @{}
if (-not $Force -and (Test-Path -LiteralPath $cacheFile)) { foreach ($l in ((Read-Text $cacheFile) -split "`n")) { if ($l) { $cache[$l] = $true } } }

$ran = @(); $reused = @(); $missing = @(); $failed = @(); $notes = @(); $newKeys = @()
$tools = Get-Commands

function Invoke-Tool([string]$name, [string]$label) {
    $command = $tools[$name]
    if (-not $command) { if ($null -eq $tools[$name]) { $script:missing += $label }; return }
    $files = $live
    if ($command -match '\{code\}') { $files = @($live | Where-Object { $_ -match '\.([cm]?[jt]sx?|vue|svelte|astro)$' }) }
    elseif ($command -match '\{py\}') { $files = @($live | Where-Object { $_ -match '\.pyi?$' }) }
    $perFile = $command -match '\{(files|code|py)\}'
    if ($perFile -and -not $files.Count) { return }
    # Related tests read more than the files they are given, so only format and lint use the narrow key.
    $scope = if ($perFile -and $name -in @('format', 'lint')) { Get-FilesKey $files } else { $allKey }
    $key = Get-Hash "$name|$command|$scope"
    if ($cache[$key]) { $script:reused += $label; return }
    $list = ($files | ForEach-Object { '"' + $_ + '"' }) -join ' '
    if ($list.Length -gt 6000) { $list = '.' } # Windows limits a command line to about 8000 characters
    $line = $command -replace '\{(files|code|py)\}', $list.Replace('$', '$$')
    $ErrorActionPreference = 'Continue'
    $out = if ($script:OnWindows) { & cmd.exe /d /s /c "$line 2>&1" } else { & sh -c "$line 2>&1" }
    $code = $LASTEXITCODE
    if ($code -eq 0) { $script:ran += $label; $script:newKeys += $key }
    else { $script:failed += $label; Write-Output "FAIL ${label}: $command"; Select-Errors @($out) | ForEach-Object { "  $_" } }
}
function Invoke-Core([string]$script, [string]$label, [string[]]$extra) {
    $ErrorActionPreference = 'Continue'
    $out = @(& $shell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot/$script" @extra)
    if ($LASTEXITCODE -eq 0) { $script:ran += $label; $script:notes += @($out | Where-Object { $_ -notmatch '^PASS' }) }
    else { $script:failed += $label; $out }
}
$baseArgs = @(); if ($Base) { $baseArgs = @('-Base', $Base) }

if ($mine.Count -or $Stage -eq 'full') {
    $laneArgs = $baseArgs; if ($Ci) { $laneArgs += '-Ci' }
    if ($Ci -or (Read-State $root).Lane) { Invoke-Core 'lane-check.ps1' 'lane' $laneArgs }
    Invoke-Core 'house-style.ps1' 'house style' $baseArgs
    if ($Stage -ne 'quick') {
        $from = if ($Base) { $Base } else { $c = (Read-State $root).Commit; if ($c) { $c } else { 'HEAD' } }
        Invoke-Git -Root $root @('rev-parse', '--verify', $from) | Out-Null
        if ($script:GitExit -ne 0) { $missing += 'floor (no commit to compare with)' }
        elseif (-not (Get-Command node -ErrorAction SilentlyContinue)) { $missing += 'floor (needs Node)' }
        else {
            $ErrorActionPreference = 'Continue'
            $out = & node "$PSScriptRoot/floor-guard.mjs" --base $from 2>&1 | ForEach-Object { "$_" }
            $code = $LASTEXITCODE
            # The guard reads every file. The core's own copies and documents only name the patterns it looks for.
            $found = @($out | Where-Object { $_ -match '^\s+\[([\w-]+)\] (.+?)(:\d+| \(file deleted\))' -and $Matches[2] -notmatch '^\.ai-core/' -and -not ($Matches[1] -in @('silenced-checker', 'unfinished-work', 'test-made-easier') -and (Test-DocPath $Matches[2])) })
            if ($code -eq 0 -or ($code -eq 1 -and -not $found.Count)) { $ran += 'floor' }
            else { $failed += 'floor'; Write-Output 'FAIL floor: these lower the bar. Fix the code instead'; if ($found.Count) { $found } else { $out } }
            $ErrorActionPreference = 'Stop'
        }
    }
    if ($Stage -eq 'full') { Invoke-Core 'secret-scan.ps1' 'secrets' $baseArgs }
    Invoke-Tool 'format' 'format'
    Invoke-Tool 'lint' 'lint'
    if ($Stage -ne 'quick') { Invoke-Tool 'types' 'types' }
    if ($Stage -eq 'task') { Invoke-Tool 'related' 'related tests' }
    if ($Stage -eq 'full') { Invoke-Tool 'test' 'tests'; Invoke-Tool 'build' 'build' }
}

if ($newKeys.Count) {
    $old = @(); if (Test-Path -LiteralPath $cacheFile) { $old = @((Read-Text $cacheFile) -split "`n" | Where-Object { $_ }) }
    Write-Text $cacheFile (((@($old + $newKeys) | Select-Object -Last 200) -join "`n") + "`n")
}
$notes
$tail = ''
if ($reused.Count) { $tail += "; already passed on this code: $($reused -join ', ')" }
if ($missing.Count) { $tail += "; NOT SET UP: $($missing -join ', ')" }
if ($failed.Count) {
    Write-Output "FAIL ${Stage}: $($failed -join ', ')$tail"
    if ($Record) { & "$PSScriptRoot/state.ps1" fail -Note "$Stage check: $($failed -join ', ')" }
    exit 1
}
if (-not $ran.Count -and -not $reused.Count) { Write-Output "PASS ${Stage}: no code changed$tail"; exit 0 }
Write-Output "PASS ${Stage}: $($mine.Count) files; $($ran -join ', ')$tail"
exit 0
