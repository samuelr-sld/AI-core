# Orchestration Patterns

How agents work together in this core, and what to avoid. Read this before adding a command or an agent.

The governing rule: **the main session orchestrates. Personas do not invoke other personas.** Claude Code enforces the second half, because a subagent cannot start another subagent.

## The patterns in use

### 1. Direct work

The orchestrator does it alone. Style-only edits, interviews and lane choice never leave the main session, because loading a second agent costs more than the work.

### 2. One agent

```
developer → orchestrator → runner | fixer | worker | reviewer → report
```

Use it when the work is one perspective on one thing. Commands such as `/core-review` and `/core-a11y` skip the routing and go straight to the agent.

### 3. Pipeline through files

```
researcher → memories/research → writer → memories/specs → architect → memories/briefs → worker → tester → reviewer
```

Each agent gets a path, reads the file and does its part. Nobody retells the content, so nothing is lost on the way. The developer approves the plan before the first worker starts. Raw web pages stay with the researcher, on the cheapest model. The researcher is skipped when there is nothing to look up.

### 4. Parallel fan-out with merge

```
                      ┌─→ reviewer         ─┐
/core-ship → fan out ─┼─→ security-auditor ─┤→ merge → go or no-go + rollback
                      └─→ tester           ─┘
```

Use it when the parts are independent, each gives a different kind of finding, and the merge is small. Start them in one turn, or they run one after another. Do not run two workers on the same files at once.

### 5. Research isolation

When a question means reading many files, send the runner or the built-in `Explore` agent and keep only the answer.

## What crosses a handover

| Send | Do not send |
|---|---|
| The path of the brief, spec or lesson | A summary of it |
| The developer's exact words, for feedback | Your reading of them |
| The current diff | The reasoning behind the last attempt |
| Failing output, only the relevant lines | The whole log |

Findings come back as written. The orchestrator adds only the decision that is needed.

## Anti-patterns

### A. A router that only routes

An agent whose whole job is choosing another agent adds a hop and loses detail. This core's orchestrator earns its place by holding the conversation, running interviews, making style-only edits, watching CI and keeping the checkpoints. If it starts paraphrasing, that is this anti-pattern.

### B. A persona that calls another persona

A reviewer that wants a security pass says so in its report. The orchestrator or the developer starts it.

### C. Paraphrasing between steps

Every retelling drops something and costs tokens twice. Pass files and exact words.

### D. Skipping a human checkpoint

An orchestrator that runs spec, plan and build in one go removes the developer where judgement matters most. Approval state is kept by a script so that this cannot happen by accident.

### E. Deep trees

One level only: main session, then agents. The merge happens in the main session.

## Agent teams

Claude Code also has agent teams, where agents message each other. It is experimental and costs more. This core does not use it. Consider it only for a hard bug with several competing causes, and ask the developer first.

## Adding a pattern

Add one only after using it at least twice in real work, and only if you can say why none of the patterns above fits.
