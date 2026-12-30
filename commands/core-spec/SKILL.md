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
4. If the spec depends on facts nobody has checked, send the `researcher` agent a short list of questions. Skip this when there is nothing to look up.
5. Send the request, word for word, with the paths of the draft and the facts file, to the `writer` agent.
6. Send the spec's path to the `architect` agent to check. Send its list back to the writer once. Show the developer anything still open.
7. Give the developer the spec to read. When they accept its scope, send the path to the `architect` agent again for the briefs.
8. Present the tasks with their risk. Wait for a clear yes, then run `state.ps1 approve -Spec <file>`.

Do not write code.
