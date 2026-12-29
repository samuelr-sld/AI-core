---
name: core-constraints
description: Set up or check the project's quality bar in CONSTRAINTS.md
argument-hint: "[check | guard | ratchet]"
disable-model-invocation: true
---

Mode: $ARGUMENTS

**Empty: set up.** Use the `constraint-driven-development` skill.

1. Read what the project already has: stack, test runner, lint rules, coverage and CI. Never ask for what you can read.
2. Ask at most four questions, one at a time, each with your best guess and a default.
3. Send the answers to the `architect` agent. It fills in `CONSTRAINTS.md` from the core template. The house style, check budget, testing and authorship rules are already in it and are not up for discussion here.
4. A worker puts the project's commands in `.ai-core/checks.json`.
5. Prove each rule: it fails on a deliberate violation and passes on clean code.

**`check`:** run `check.ps1 -Stage full` and report.

**`guard`:** run `node .ai-core/scripts/floor-guard.mjs --base <branch>` and report anything that lowers the bar: weaker limits, skipped or deleted tests, silenced checks, unfinished code, new exceptions.

**`ratchet`:** measure today's values and record them in `CONSTRAINTS.md` as the level that must not get worse.
