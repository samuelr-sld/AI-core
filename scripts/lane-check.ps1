# Decides whether a change may stay in its lane. The lane an agent picked is only a proposal.
#   lane-check.ps1                 the current task, compared with where it started
#   lane-check.ps1 -Base origin/main -Ci   a whole pull request
param([string]$Base, [switch]$Ci, [ValidateSet('', 'tweak', 'chore', 'small', 'full')][string]$Lane = '')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/lib/common.ps1"
$root = Get-RepoRoot
if (-not $root) { Write-Output 'FAIL lane: not inside a git repository'; exit 2 }
$state = Read-State $root
if (-not $Lane) { $Lane = $state.Lane }
if (-not $Lane) { $Lane = 'small' } # nothing recorded: hold it to the strict rule

# Paths are split on case first, so LoginForm.tsx reads as login-form.tsx.
$pathRules = [ordered]@{
    'authentication' = '(^|[/._-])(auth|authn|authz|oauth2?|login|logout|signin|signup|sign-(in|up)|passwords?|permissions?|rbac|jwt|sso|mfa)([/._-]|$)|\.rules$|(^|/)database\.rules\.json$'
    'secrets'        = '(^|/)\.env(\.(?!example|sample|template)[\w-]+)?$|(^|[/._-])(secrets?|credentials?|keychain|vault|safe-storage)([/._-]|$)|\.(pem|key|p12|pfx|jks|keystore)$'
    'payments'       = '(^|[/._-])(payments?|billing|checkout|stripe|paypal|paymongo|gcash|invoices?|payouts?|refunds?|subscriptions?)([/._-]|$)'
    'migrations'     = '(^|[/._-])migrations?([/._-]|$)|(^|/)alembic/|\.sql$|(^|/)schema\.prisma$'
    'personal data'  = '(^|[/._-])(gdpr|privacy|personal-data|pii|kyc)([/._-]|$)'
}
$textRules = [ordered]@{
    'authentication' = '\bjwt\.|\bbcrypt|\bargon2|\bpassport\.|\bsignIn(With|\()|\bcreateUserWith|\bverify(Id)?Token|\bhashPassword|\bisAuthenticated|\bisAdmin\b|\bhasRole\b|\bhasPermission|\bauthorize\(|\bhttpOnly\b|\bcontextIsolation\b|\bnodeIntegration\b|\bwebSecurity\b'
    'secrets'        = '\benv(\.|\[.)\w*(KEY|SECRET|TOKEN|PASSWORD)|\b(api[_-]?key|client[_-]?secret|access[_-]?token|refresh[_-]?token|private[_-]?key)\b\s*[:=]|\bsafeStorage\b'
    'payments'       = '\bstripe\b|\bpaypal\b|\bpaymongo\b|\bpaymentIntent|\bcharge(Card|Customer)|\brefund\('
    'migrations'     = '\b(ALTER|CREATE|DROP|TRUNCATE)\s+(TABLE|COLUMN|INDEX|DATABASE|SCHEMA|TYPE)\b|\b(add|drop|rename)Column\b|\b(create|drop)Table\b'
    'data deletion'  = '\bDELETE\s+FROM\b|\bdelete(Many|One|Doc|Object|User)\b|\.destroy\(|\bdropDatabase\b|\b(fs|fsp|promises)\.(rm|rmdir|unlink)(Sync)?\(|\brimraf\b|\bshutil\.rmtree\b|\bos\.(remove|unlink)\(|\bRemove-Item\b|\btrashItem\('
    'personal data'  = '\b(dateOfBirth|date_of_birth|birthDate|birth_date|socialSecurity\w*|ssn|passportNumber|passport_number|nationalId|national_id|homeAddress|home_address|phoneNumber|phone_number|medicalRecord\w*)\b'
}

function Split-Case([string]$p) { ([regex]::Replace($p, '([a-z0-9])([A-Z])', '$1-$2')).ToLower() }

# What is left of a line once everything purely visual is taken out.
$visualKeys = 'ease|easing|transition\w*|animation\w*|duration|delay|stiffness|damping|color|fill|stroke|font\w*|letterSpacing|lineHeight|padding\w*|margin\w*|gap|rowGap|columnGap|width|height|(min|max)(Width|Height)|border\w*|background\w*|opacity|shadow\w*|weight|size'
function Get-Meaning([string]$t) {
    $t = [regex]::Replace($t, '\b(class|className)=("[^"]*"|''[^'']*''|\{\s*("[^"]*"|''[^'']*''|`[^`$]*`)\s*\})', '')
    $t = [regex]::Replace($t, '\bstyle=("[^"]*"|''[^'']*'')', '')
    $t = [regex]::Replace($t, "\b($visualKeys)(\s*[:=]\s*\{?\s*)(""[^""]*""|'[^']*'|-?[\d.]+)", '$1')
    return ($t -replace '\s+', ' ').Trim()
}
function Test-VisualOnly($file) {
    if ($file.Deleted) { return $false }
    if (Test-StylePath $file.Path) { return $true }
    if ($file.Path -match '(^|/)DESIGN\.md$') { return $true }
    if (-not (Test-VisualPath $file.Path)) { return $false }
    $was = ($file.Removed | ForEach-Object { Get-Meaning $_.Text } | Where-Object { $_ }) -join "`n"
    $now = ($file.Added | ForEach-Object { Get-Meaning $_.Text } | Where-Object { $_ }) -join "`n"
    return $was -ceq $now
}

try { $changes = Get-Changes -Root $root -Base $Base } catch { Write-Output "FAIL lane: $_"; exit 2 }
$changes = @($changes | Where-Object { $_.Path -notmatch '^(memories|\.ai-core)/' -and -not (Test-GeneratedPath $_.Path) })

$hits = @(); $notVisual = @()
foreach ($f in $changes) {
    if (Test-VisualOnly $f) { continue }
    $notVisual += $f.Path
    if (Test-DocPath $f.Path) { continue }
    $isTest = Test-TestPath $f.Path
    $p = Split-Case $f.Path
    foreach ($k in $pathRules.Keys) { if (-not $isTest -and $p -match $pathRules[$k]) { $hits += "[$k] $($f.Path)" } }
    if ($isTest) { continue }
    foreach ($k in $textRules.Keys) {
        # Removed lines count too: taking out a permission check is as risky as adding one.
        $line = @($f.Added) + @($f.Removed) | Where-Object { $_.Text -match $textRules[$k] } | Select-Object -First 1
        if ($line) { $hits += "[$k] $($f.Path):$($line.Line)" }
    }
}
$hits = @($hits | Select-Object -Unique)

function Stop-Lane([string]$why, [string[]]$detail) {
    Write-Output "FAIL lane: $why"
    $detail | Select-Object -First 15 | ForEach-Object { "  $_" }
    if ($detail.Count -gt 15) { "  and $($detail.Count - 15) more" }
    exit 1
}

if ($Ci) {
    # A pull request can hold several tasks, so look for a high-risk full lane anywhere in its log.
    if ($hits.Count) {
        if (-not ($state.Log | Where-Object { $_ -match ' start full HIGH ' -or $_ -match ' approve ' })) { Stop-Lane 'sensitive changes without the full lane' $hits }
        $specs = @($state.Log | ForEach-Object { if ($_ -match ' approve (memories/specs/\S+\.md) \w{16}$') { $Matches[1] } } | Select-Object -Unique)
        $good = @($specs | Where-Object { -not (Get-ApprovalProblem $root $_ $state.Log) -and (Read-Text (Join-Path $root $_)) -match '(?m)^Risk:[ \t]*HIGH' })
        if (-not $good.Count) { Stop-Lane 'sensitive changes need an approved spec marked Risk: HIGH' $hits }
    }
    Write-Output "PASS lane: pull request, $($changes.Count) files, $($hits.Count) sensitive"
    exit 0
}
if ($Lane -eq 'full') {
    if ($hits.Count -and $state.Risk -ne 'HIGH') { Stop-Lane 'sensitive changes, but the risk is not HIGH. Mark the spec and brief HIGH and get the change approved' $hits }
    # Specs, DESIGN.md and other documents may change while planning. Code may not.
    if (@($changes | Where-Object { -not (Test-DocPath $_.Path) }).Count) {
        $why = Get-ApprovalProblem $root $state.Spec $state.Log
        if ($why) { Stop-Lane "code changed before approval: $why" @() }
    }
}
elseif ($hits.Count) { Stop-Lane "sensitive changes cannot stay in the $Lane lane. Move this to the full lane, Risk: HIGH" $hits }
elseif ($Lane -eq 'tweak' -and $notVisual.Count) { Stop-Lane 'more than a visual tweak. Move this to the small change lane' $notVisual }
Write-Output "PASS lane: $Lane, $($changes.Count) files"
exit 0
