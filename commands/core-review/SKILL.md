---
name: core-review
description: Review the current change in a fresh context, blocking only on what matters
argument-hint: "[branch, files or commit]"
disable-model-invocation: true
---

Scope: $ARGUMENTS. Empty means everything changed since the current task started.

1. Send the scope, and the paths of the brief and spec if they exist, to the `reviewer` agent. Do not describe the change or defend it. Use `model: opus` if `state.ps1 show` says the risk is HIGH.
2. If the change answers feedback, include the developer's exact words.
3. Return the report as it came. Blocking findings need a fix. Notes do not.

If the reviewer recommends a security, accessibility or performance pass, say so and let the developer decide. A HIGH change always gets the `security-auditor`.
