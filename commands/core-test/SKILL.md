---
name: core-test
description: Test the current change, or write a failing test that reproduces a bug
argument-hint: "[bug or area to test]"
disable-model-invocation: true
---

Focus: $ARGUMENTS

Send this to the `tester` agent with the current brief's path, if there is one. It uses `test-driven-development`.

- **For a bug:** it writes a test that reproduces the bug and shows that it fails. Then a worker fixes the code, and the tester confirms the test passes.
- **For a change:** it checks each acceptance point, adds the missing edge cases, and runs `check.ps1 -Stage task -Record` once.
- **For a running interface:** it also uses `browser-testing-with-devtools`.

Return its report as it came.
