---
name: core-simplify
description: Make working code easier to read without changing what it does
argument-hint: "[files or function]"
disable-model-invocation: true
---

Target: $ARGUMENTS. Empty means the code changed most recently.

This is its own task. Never mix it into a feature or a fix.

1. Start the small lane: `state.ps1 start -Lane small -Feature "Simplify <target>"`.
2. Send the target to the `frontend` or `backend` agent with the `code-simplification` skill. Behaviour must stay exactly the same, so existing tests pass without being edited.
3. Code between `simplify-ignore-start` and `simplify-ignore-end` stays as it is.
4. The `tester` agent runs `check.ps1 -Stage task -Record`.

Report what was removed and why it was safe. If the result is not clearly easier to read, undo it.
