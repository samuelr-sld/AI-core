---
name: core-build
description: Build the next approved brief, or every remaining one with "auto"
argument-hint: "[auto]"
disable-model-invocation: true
---

Mode: $ARGUMENTS. Empty means one brief. `auto` means every remaining brief.

Run `state.ps1 show` first. If the approval line says no, stop and present the plan. Never build without it.

## One brief

1. Pick the next unticked brief in the spec's `## Plan` whose dependencies are done, and run `state.ps1 task -Task <brief>`.
2. Send its path to the `frontend` or `backend` agent. The worker uses `incremental-implementation`, and `test-driven-development` for logic and bugs.
3. Send the brief's path to the `tester` agent, which runs `check.ps1 -Stage task -Record`.
4. If it fails, send the failing lines back to the worker. A script counts the attempts and stops the work at three.
5. When it passes, tick the brief in the plan and commit locally.
6. Say what was built and stop.

## Auto

The plan is already approved, so do not ask again between briefs.

1. Run `git status --short`. If there are changes that do not belong to this feature, stop and ask how to handle them.
2. Repeat the steps above for each brief, in order, with one commit each. Stage only the files that brief touched.
3. After the last brief, the tester runs `check.ps1 -Stage full -Record` once. Then the `reviewer` agent reviews the whole change, on Opus with the `security-auditor` beside it if the risk is HIGH.
4. Finish with a summary: what was built, tests added, what was not checked, and the review notes.
5. Follow the orchestrator's Finishing steps: `state.ps1 ship`, the pull request, then `ci.ps1` until it passes or the attempts run out.

## Stop and ask, in both modes

- The attempts are used up
- The brief and the code disagree, or a decision is missing
- The next step deletes data, changes a schema, deploys, or cannot be undone, even though the plan is approved
