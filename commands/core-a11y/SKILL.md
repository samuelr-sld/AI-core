---
name: core-a11y
description: Audit a screen or change against WCAG 2.2 AA
argument-hint: "[url, screen or files]"
disable-model-invocation: true
---

Target: $ARGUMENTS

Send the target to the `accessibility-auditor` agent. It uses `accessibility-engineering`.

- **With a running page or a saved report:** it runs `audit-a11y.ps1`, then checks the keyboard, focus, contrast and structure by hand.
- **With source code only:** it looks for known patterns and says that nothing was measured.

Tell the agent which of the two you expect, so it can say if something is missing. Return the report as it came. Fixes are separate work for the `frontend` agent.
