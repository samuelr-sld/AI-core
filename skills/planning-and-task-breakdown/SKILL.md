---
name: planning-and-task-breakdown
description: Breaks work into ordered tasks. Use when you have a spec or clear requirements and need to break work into implementable tasks. Use when a task feels too large to start, when you need to estimate scope, or when parallel work is possible.
---

# Planning and Task Breakdown

## Overview

Decompose work into small, verifiable tasks with explicit acceptance criteria. Good task breakdown is the difference between an agent that completes work reliably and one that produces a tangled mess. Every task should be small enough to implement, test, and verify in a single focused session.

## When to Use

- You have a spec and need to break it into implementable units
- A task feels too large or vague to start
- Work needs to be parallelized across multiple agents or sessions
- You need to communicate scope to a human
- The implementation order isn't obvious

**When NOT to use:** Single-file changes with obvious scope, or when the spec already contains well-defined tasks.

## The Planning Process

### Step 1: Read First

Before writing any code, operate in read-only mode:

- Read `memories/INDEX.md`, the spec, and the lessons and decisions that apply
- Read the relevant codebase sections and identify existing patterns
- Map dependencies between components
- Note risks and unknowns

For a clear request, ask up to three clarifying questions before planning. Send a vague one back for an interview instead of guessing.

**Do NOT write code during planning.** The output is one brief per task in `memories/briefs/`, plus an ordered list of them in the spec's `## Plan` section.

### Step 2: Identify the Dependency Graph

Map what depends on what:

```
Database schema
    │
    ├── API models/types
    │       │
    │       ├── API endpoints
    │       │       │
    │       │       └── Frontend API client
    │       │               │
    │       │               └── UI components
    │       │
    │       └── Validation logic
    │
    └── Seed data / migrations
```

Implementation order follows the dependency graph bottom-up: build foundations first.

### Step 3: Slice Vertically

Instead of building all the database, then all the API, then all the UI, build one complete feature path at a time:

**Bad (horizontal slicing):**
```
Task 1: Build entire database schema
Task 2: Build all API endpoints
Task 3: Build all UI components
Task 4: Connect everything
```

**Good (vertical slicing):**
```
Task 1: User can create an account (schema + API + UI for registration)
Task 2: User can log in (auth schema + API + UI for login)
Task 3: User can create a task (task schema + API + UI for creation)
Task 4: User can view task list (query + API + UI for list view)
```

Each vertical slice delivers working, testable functionality.

### Step 4: Write Tasks

Write one brief per task, saved as `memories/briefs/[feature]-[NN]-[short-name].md`. Use `.ai-core/templates/brief.md`:

```markdown
# Brief: [Short descriptive title]

Spec: memories/specs/[feature].md
Agent: frontend | backend
Depends on: [brief file, or none]
Risk: HIGH | NORMAL

## Task
[One sentence.]

## Acceptance
- [ ] [Specific, testable condition]

## Files
- `src/path/to/file.ts`

## Contract
[API, message or data shape, or none]

## Out of scope
- [What must not change]

## Lessons
- [Path of each lesson that applies, or none]
```

**Risk is HIGH** for authentication, secrets, payments, migrations, data deletion and personal data. HIGH briefs are reviewed by the reviewer on Opus and by the security auditor.

A worker rejects a brief with a missing field instead of guessing, so fill in every one.

### Step 5: Order and Checkpoint

Arrange tasks so that:

1. Dependencies are satisfied (build foundation first)
2. Each task leaves the system in a working state
3. Verification checkpoints occur after every 2-3 tasks
4. High-risk tasks are early (fail fast)

Add explicit checkpoints to the plan section:

```markdown
## Checkpoint: After Tasks 1-3
- [ ] Checks pass for each task
- [ ] Core user flow works end-to-end
```

## Task Sizing Guidelines

| Size | Files | Scope | Example |
|------|-------|-------|---------|
| **XS** | 1 | Single function or config change | Add a validation rule |
| **S** | 1-2 | One component or endpoint | Add a new API endpoint |
| **M** | 3-5 | One feature slice | User registration flow |
| **L** | 5-8 | Multi-component feature | Search with filtering and pagination |
| **XL** | 8+ | **Too large: break it down further** | none |

If a task is L or larger, it should be broken into smaller tasks. An agent performs best on S and M tasks.

**When to break a task down further:**
- It would take more than one focused session (roughly 2+ hours of agent work)
- You cannot describe the acceptance criteria in about 3 to 5 bullet points
- It touches two or more independent subsystems (e.g., auth and billing)
- You find yourself writing "and" in the task title (a sign it is two tasks)

## Output Files

- **Plan:** the `## Plan` section of the spec in `memories/specs/`. It holds the approach, the ordered list of briefs, checkpoints, risks and open questions.
- **Briefs:** one file per task in `memories/briefs/`.

There is no separate plan or to-do file. `memories/STATE.md` tracks the current task and is written by a script.

**One approval.** The developer approves the spec and its briefs together, once per feature. Later tasks go straight to build. Ask again only if the plan changes.

**Never overwrite unfinished briefs.** Before writing, check `memories/STATE.md` and the existing briefs:

- Same feature being replanned: update its briefs and say what changed. If the spec was already approved, the change goes in a follow-up spec with its own approval.
- Different feature in progress: **stop and ask.** Its briefs may be mid-build in another session.

### Plan Section Template

```markdown
## Plan

Approach: [two or three sentences]

1. [ ] memories/briefs/[feature]-01-[name].md: [one line]
2. [ ] memories/briefs/[feature]-02-[name].md: [one line]
   Checkpoint: [what must work here]

Risks:
| Risk | Impact | Mitigation |
|------|--------|------------|
| [Risk] | High / Medium / Low | [Strategy] |

Open questions:
- [Question that needs the developer]
```

## Parallelization Opportunities

When multiple agents or sessions are available:

- **Safe to parallelize:** Independent feature slices, tests for already-implemented features, documentation
- **Must be sequential:** Database migrations, shared state changes, dependency chains
- **Needs coordination:** Features that share an API contract (define the contract first, then parallelize)

## Common Rationalizations

| Rationalization | Reality |
|---|---|
| "I'll figure it out as I go" | That's how you end up with a tangled mess and rework. 10 minutes of planning saves hours. |
| "The tasks are obvious" | Write them down anyway. Explicit tasks surface hidden dependencies and forgotten edge cases. |
| "Planning is overhead" | Planning is the task. Implementation without a plan is just typing. |
| "I can hold it all in my head" | Context windows are finite. Written plans survive session boundaries and compaction. |
| "The old briefs are stale, I'll just replace them" | They may be mid-build in another session. Overwriting them destroys work state that exists nowhere else. Stop and ask. |

## Red Flags

- Starting implementation without a brief
- Overwriting briefs for a feature that is still in progress, without asking
- A plan or to-do list kept anywhere outside `memories/`
- Tasks that say "implement the feature" without acceptance criteria
- No verification steps in the plan
- All tasks are XL-sized
- No checkpoints between tasks
- Dependency order isn't considered

## Verification

Before starting implementation, confirm:

- [ ] Every task has acceptance criteria
- [ ] Every task has a verification step
- [ ] Task dependencies are identified and ordered correctly
- [ ] Every brief is saved in `memories/briefs/`, has every field filled in, and is listed in the spec's plan
- [ ] No unfinished brief was overwritten without explicit confirmation
- [ ] Every brief has a risk rating
- [ ] No task touches more than ~5 files
- [ ] Checkpoints exist between major phases
- [ ] The developer has approved the spec and plan together

## See Also

Acceptance criteria are per-task and answer "did we build the right thing?". They sit on top of the project-wide Definition of Done, the standing bar every task clears before it counts as done. See `references/shared/definition-of-done.md`.
