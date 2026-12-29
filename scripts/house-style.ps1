# House style check on changed lines. Quiet on a pass.
#   house-style.ps1 [-Base ref] [-Staged] [-All] [-TextOnly]
# FAIL rules block. LOOK lines are likely glows or filler that a person or the reviewer decides.
# Approved exceptions go in .ai-core/style-exceptions.txt, one path per line; the guard hook asks before edits to it.
param([string]$Base, [switch]$Staged, [switch]$All, [switch]$TextOnly)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$root = Get-RepoRoot
if (-not $root) { Write-Output 'FAIL house-style: not inside a git repository'; exit 2 }

$dash = [string][char]0x2014
$textRules = [ordered]@{
    'em dash'     = "$dash|&mdash;|&#8212;|&#x2014;|\\u2014"
    'lorem ipsum' = '(?i)\blorem ipsum\b'
}
$uiRules = [ordered]@{
    'icons not from Phosphor' = '(?i)(from\s+|require\(\s*|import\s+|import\(\s*)[''"](lucide[\w-]*|react-icons[\w/-]*|@heroicons/[\w/-]+|@fortawesome/[\w/-]+|font-?awesome[\w/-]*|@mui/icons-material[\w/-]*|@material-ui/icons[\w/-]*|@tabler/icons[\w-]*|react-feather|feather-icons|ionicons[\w/-]*|@ionic/icons|@radix-ui/react-icons|bootstrap-icons[\w/-]*|remixicon[\w/-]*|@remixicon/[\w-]+|@iconify/[\w-]+|@expo/vector-icons[\w/-]*|material-symbols[\w/-]*)|class(Name)?=["''][^"'']*\b(fa-(solid|regular|brands|light)|fas|far|fab|material-icons|material-symbols-\w+|bi bi-)'
    'gradient'                = '(?i)\b(repeating-)?(linear|radial|conic)-gradient\(|\bbg-gradient-to-\w+|\bbg-(linear|radial|conic)(-|\b(?=[\s"''`]))|<(Linear|Radial)Gradient\b|\bLinearGradient\b'
    'uppercase label'         = '(?i)text-transform\s*:\s*uppercase|\btextTransform\s*:\s*[''"]uppercase|(class(Name)?=|[''"`][\w:\[\]./ -]*\s?)["''`]?(?<![\w-])uppercase(?![\w-])(?=[\w:\[\]./ -]*["''`])'
}
$packageRule = '(?i)^\s*"(lucide[\w-]*|react-icons|@heroicons/[\w-]+|@fortawesome/[\w-]+|font-awesome|@mui/icons-material|@tabler/icons[\w-]*|react-feather|feather-icons|ionicons|@radix-ui/react-icons|bootstrap-icons|remixicon|@remixicon/[\w-]+|@iconify/[\w-]+)"\s*:'
$lookRules = [ordered]@{
    'possible glow'         = '(?i)\b(box-shadow|boxShadow|text-shadow|textShadow)\b\s*:\s*[''"]?\s*0(px)?\s+0(px)?\s+[1-9]|drop-shadow\(\s*0(px)?\s+0(px)?\s+[1-9]|\bshadow-\[0_0_|\b(drop-)?shadow-(red|orange|amber|yellow|lime|green|emerald|teal|cyan|sky|blue|indigo|violet|purple|fuchsia|pink|rose|primary|accent)\b|\bblur-(2xl|3xl)\b'
    'possible typed capitals' = '>\s*[A-Z]{4,}(\s+[A-Z]{2,})+\s*<'
}

$exceptions = @()
$file = Join-Path $root '.ai-core/style-exceptions.txt'
if (Test-Path -LiteralPath $file) { $exceptions = @((Read-Text $file) -split "`r?`n" | ForEach-Object { ($_ -replace '\s+#.*$', '').Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') }) }

try { $changes = Get-Changes -Root $root -Base $Base -Staged:$Staged -All:$All } catch { Write-Output "FAIL house-style: $_"; exit 2 }
$bad = @(); $look = @(); $n = 0
foreach ($f in $changes) {
    $p = $f.Path
    # The check itself has to name what it looks for, and licence texts are not ours to edit.
    if ((Test-GeneratedPath $p) -or $p -match '^(\.ai-core/|scripts/(house-style\.ps1|core-test\.mjs)$|evals/)' -or $p -match '(^|/)(LICENSE|NOTICE)[^/]*$' -or $exceptions -contains $p) { continue }
    $n++
    $rules = [ordered]@{}
    # Documents may name the filler rule. They still may not use em dashes.
    foreach ($k in $textRules.Keys) { if ($k -ne 'lorem ipsum' -or -not (Test-DocPath $p)) { $rules[$k] = $textRules[$k] } }
    $isUi = -not $TextOnly -and -not (Test-DocPath $p) -and ((Test-VisualPath $p) -or $p -match '\.(ts|js|mjs|cjs)$') -and -not (Test-TestPath $p)
    if ($isUi) { foreach ($k in $uiRules.Keys) { $rules[$k] = $uiRules[$k] } }
    if ($p -match '(^|/)package\.json$') { $rules['icons not from Phosphor'] = $packageRule }
    foreach ($a in $f.Added) {
        if ($a.Text.Length -gt 5000) { continue }
        foreach ($k in $rules.Keys) { if ($a.Text -match $rules[$k]) { $bad += "[$k] ${p}:$($a.Line)" } }
        if ($isUi) { foreach ($k in $lookRules.Keys) { if ($a.Text -cmatch $lookRules[$k]) { $look += "[$k] ${p}:$($a.Line)" } } }
    }
}
if ($bad.Count) { Write-Output "FAIL house-style: $($bad.Count) broken" } else { Write-Output "PASS house-style: $n files" }
$bad | Select-Object -First 25 | ForEach-Object { "  $_" }
if ($bad.Count -gt 25) { "  and $($bad.Count - 25) more" }
if ($look.Count) { "LOOK house-style: check these by eye"; $look | Select-Object -First 10 | ForEach-Object { "  $_" } }
if ($bad.Count) { exit 1 }
exit 0
