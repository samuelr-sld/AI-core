# Runs axe-core and pa11y on a page and merges the results, grouped by severity.
#   audit-a11y.ps1 url  <url>  [-Json]
#   audit-a11y.ps1 file <path> [-Json]     pa11y only
# Needs Node. npx fetches both tools at the pinned versions below.
param(
    [Parameter(Mandatory, Position = 0)][ValidateSet('url', 'file')][string]$Mode,
    [Parameter(Mandatory, Position = 1)][string]$Target,
    [switch]$Json
)
$ErrorActionPreference = 'Continue'
$AxeVersion = '4.13.0'
$Pa11yVersion = '9.1.1'
function Stop-Audit([string]$why) { [Console]::Error.WriteLine("audit-a11y: $why"); exit 1 }
if ($Mode -eq 'url' -and $Target -notmatch '^https?://[^\s"''`$&|<>^%]+$') { Stop-Audit 'the url must start with http:// or https:// and contain no shell characters' }
if ($Mode -eq 'file' -and (-not (Test-Path -LiteralPath $Target) -or $Target -match '["`$&|<>^%]')) { Stop-Audit "cannot use the file $Target" }
$temp = Join-Path ([System.IO.Path]::GetTempPath()) "a11y-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $temp | Out-Null
$npx = if ($env:AUDIT_A11Y_NPX) { $env:AUDIT_A11Y_NPX } else { 'npx' } # the tests point this at a stand-in

# A report counts only if the tool finished and the shape is right. pa11y exits 2 when it found problems.
function Read-Report([string]$tool, [string]$file, [int]$code) {
    if (-not (Test-Path -LiteralPath $file) -or (Get-Item -LiteralPath $file).Length -eq 0) { return @{ Status = 'failed' } }
    if (($tool -eq 'axe' -and $code -ne 0) -or ($tool -eq 'pa11y' -and $code -notin @(0, 2))) { return @{ Status = 'failed' } }
    $raw = [System.IO.File]::ReadAllText($file).Trim()
    if (-not $raw.StartsWith('[')) { return @{ Status = 'invalid-report' } }
    try { $data = ConvertFrom-Json $raw } catch { return @{ Status = 'invalid-report' } }
    $items = @($data | Where-Object { $null -ne $_ })
    if ($tool -eq 'axe' -and (-not $items.Count -or @($items | Where-Object { $_.PSObject.Properties.Name -notcontains 'violations' }).Count)) { return @{ Status = 'invalid-report' } }
    return @{ Status = 'completed'; Items = $items }
}
try {
    $axe = @{ Status = 'not-run'; Items = @() }; $axeExit = -1
    if ($Mode -eq 'url') {
        & $npx --yes "@axe-core/cli@$AxeVersion" $Target --dir $temp --save axe.json 2>&1 | Out-Null
        $axeExit = $LASTEXITCODE
        $axe = Read-Report 'axe' (Join-Path $temp 'axe.json') $axeExit
    }
    $out = & $npx --yes "pa11y@$Pa11yVersion" $Target --reporter json 2>$null
    $paExit = $LASTEXITCODE
    [System.IO.File]::WriteAllText((Join-Path $temp 'pa11y.json'), ($out -join "`n"))
    $pa = Read-Report 'pa11y' (Join-Path $temp 'pa11y.json') $paExit
    $tools = "@axe-core/cli@$AxeVersion=$($axe.Status) (exit $axeExit), pa11y@$Pa11yVersion=$($pa.Status) (exit $paExit)"
    # Never turn a partial run into a clean result.
    if ($pa.Status -ne 'completed' -or ($Mode -eq 'url' -and $axe.Status -ne 'completed')) { Stop-Audit "incomplete audit, so no total is reported. $tools" }
    $found = @()
    foreach ($run in $axe.Items) {
        foreach ($v in @($run.violations | Where-Object { $_ })) {
            $impact = if ($v.impact) { $v.impact } else { 'minor' }
            $found += [pscustomobject]@{ source = 'axe-core'; impact = $impact; id = $v.id; message = $v.help; helpUrl = $v.helpUrl; targets = @($v.nodes | ForEach-Object { "$($_.target)" }) }
        }
    }
    # pa11y has no severity scale. Type 1 is an error, which axe would rate serious.
    foreach ($i in $pa.Items) {
        $impact = if ($i.typeCode -eq 1) { 'serious' } elseif ($i.typeCode -eq 2) { 'moderate' } else { 'minor' }
        $found += [pscustomobject]@{ source = 'pa11y'; impact = $impact; id = $i.code; message = $i.message; helpUrl = ''; targets = @("$($i.selector)") }
    }
    $sum = [ordered]@{ violations = $found.Count }
    foreach ($s in 'critical', 'serious', 'moderate', 'minor') { $sum[$s] = @($found | Where-Object { $_.impact -eq $s }).Count }
    if ($Json) { [ordered]@{ tool = 'audit-a11y'; tools = $tools; summary = $sum; violations = $found } | ConvertTo-Json -Depth 6; exit 0 }
    "Accessibility audit: $($sum.violations) problems ($($sum.critical) critical, $($sum.serious) serious, $($sum.moderate) moderate, $($sum.minor) minor)"
    "Tools: $tools"
    foreach ($f in $found) { "[$($f.impact)] $($f.message)"; $f.targets | Select-Object -First 3 | ForEach-Object { "  $_" } }
    exit 0
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -Confirm:$false }
