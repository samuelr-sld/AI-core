# Constraints

Read this before writing code. Do not weaken it to make a change pass.

## Floor

- No new comments that silence a checker, such as `@ts-ignore` or `eslint-disable`
- No unfinished stubs and no empty `catch` blocks
- No skipped, weakened or deleted tests without the developer's approval
- No secrets in the code or in `memories/`
- Every bug fix has a test that failed before the fix
- The developer is the only author: no AI credit anywhere

## House style

- Icons come from Phosphor only
- No gradients and no glows
- No uppercase labels: use sentence case
- No filler text and no lorem ipsum
- No em dashes
- Exceptions: listed in `.ai-core/style-exceptions.txt`, with the developer's approval

## Lanes

- Changes to authentication, secrets, payments, migrations, data deletion or personal data: full lane, Risk HIGH, approved spec
- Attempts per task: at most 3

## Checks

| Dimension | Rule | Checked by | Runs at |
|---|---|---|---|
| House style | Zero broken rules | `house-style.ps1` | end of turn, commit, CI |
| Lane | Sensitive changes only in the full lane | `lane-check.ps1` | end of turn, CI |
| Format and lint | Zero errors on changed files | `check.ps1 -Stage quick` | end of turn |
| Types and related tests | Zero errors | `check.ps1 -Stage task` | task end |
| Floor | Nothing above is lowered | `floor-guard.mjs` | task end, CI |
| Secrets | None found | `secret-scan.ps1` | commit, CI |
| Tests and build | All pass | `check.ps1 -Stage full` | once before review, CI |
| Packages | No high or critical advisories | `npm audit --audit-level=high` | CI |

## Measured, not enforced yet

| Metric | Today | Direction |
|---|---|---|

## Exceptions

| ID | Rule | Path | Reason | Owner | Expires |
|---|---|---|---|---|---|
