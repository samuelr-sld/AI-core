---
name: core-plan
description: Turn an existing draft spec into ordered briefs, or replan one
argument-hint: "[spec file]"
disable-model-invocation: true
---

Spec: $ARGUMENTS. If empty, use the draft in `memories/specs/`. If there is more than one, ask which.

1. Check `memories/STATE.md`. If a different feature is in progress, stop and ask before touching its briefs.
2. Send the spec's path to the `architect` agent. It uses `planning-and-task-breakdown`, writes one brief per task in `memories/briefs/`, and lists them in the spec's `## Plan` section.
3. If the spec was already approved, the architect writes a follow-up spec instead, because the plan is part of what was approved.
4. Present the plan and wait for a clear yes, then run `state.ps1 approve -Spec <file>`.

Do not write code.
