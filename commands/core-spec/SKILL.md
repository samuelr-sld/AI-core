---
name: core-spec
description: Write the spec, plan and briefs for a feature, ready for one approval
argument-hint: "[what to build]"
disable-model-invocation: true
---

Request: $ARGUMENTS

1. Start the full lane if it is not running: `state.ps1 start -Lane full -Feature "<name>"`, with `-Risk HIGH` for authentication, secrets, payments, migrations, data deletion or personal data.
2. If the request is vague, run the `interview-me` skill first and save the confirmed goal at the top of a draft in `memories/specs/`.
3. If it changes something that already has an approved spec, ask for a follow-up spec, not an edit.
4. Send the request, word for word, and the draft's path to the `architect` agent. It uses `spec-driven-development` and `planning-and-task-breakdown`, and returns the spec and briefs.
5. Present the package once: what will be built, what is out of scope, the tasks with their risk, and open questions. Wait for a clear yes, then run `state.ps1 approve -Spec <file>`.

Do not write code.
