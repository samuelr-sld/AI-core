---
name: core-ship
description: Check a release from three sides at once and recommend go or no-go
argument-hint: "[version or scope]"
disable-model-invocation: true
---

Release: $ARGUMENTS

Use the `shipping-and-launch` skill. This command recommends. The developer decides, and nothing is pushed, tagged, published or deployed without their yes.

## 1. Look from three sides

Start all three in the same turn, so they run at the same time:

- `reviewer`: review everything in the release. Use `model: opus` if any part is rated HIGH.
- `security-auditor`: secrets, authentication, data, dependencies, and the desktop checklist for a desktop app.
- `tester`: run `check.ps1 -Stage full -Record` and list what is untested.

For new screens, also start the `accessibility-auditor`.

## 2. Bring it together

Do this yourself. Remove duplicates, and check what the agents do not cover: settings, migrations, monitoring, documentation and the changelog.

## 3. Recommend

```markdown
## Release: go | no-go

### Blocking
- [Agent] file:line. The problem.

### Accepted risks
- The risk, and what limits it.

### Rollback
- When to roll back, the exact steps, and how long it takes.

### Not checked
- What nobody verified.
```

A Critical finding, a failed check or a missing rollback plan means no-go, unless the developer accepts the risk in writing here.
