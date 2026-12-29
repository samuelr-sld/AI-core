---
name: spec-driven-development
description: Creates specs before coding. Use when starting a new project, feature, or significant change and no specification exists yet. Use when drafting a PRD or requirements document with objectives and scope, or when requirements are unclear, ambiguous, or only exist as a vague idea. Use when a single requirement spans several independently testable capabilities and needs decomposing into a capability map of modules before specifying. Use when evolving a shipped spec, scoping a V1, deferring ideas to a V2 backlog, or writing a follow-up spec for a change to an existing feature.
---

# Spec-Driven Development

## Overview

Write a structured specification before writing any code. The spec is the shared source of truth between you and the human engineer: it defines what we're building, why, and how we'll know it's done. Code without a spec is guessing.

## When to Use

- Starting a new project or feature
- Requirements are ambiguous or incomplete
- The change touches multiple files or modules
- You're about to make an architectural decision
- The task would take more than 30 minutes to implement

**When NOT to use:** Single-line fixes, typo corrections, or changes where requirements are unambiguous and self-contained.

## The Gated Workflow

Spec-driven development has four phases, preceded by a scope check (Phase 0) that activates only when one request bundles several independently testable capabilities. Nothing is built until the developer approves.

```
SPECIFY ──→ PLAN + BRIEFS ──→ APPROVAL ──→ IMPLEMENT
                                 │
                                 ▼
                        developer, once per feature
```

Spec, plan and briefs are approved together, once. Do not ask for a separate approval of the spec. If the developer asks for changes, change those points and present the package again.

### Phase 0: Scope Check

Most requests describe one capability. If this one does, skip this phase and go straight to Specify: Phase 0 exists for the exception, not the rule, and it puts no hierarchy on single-capability features.

**Detection.** Decompose before specifying when a single requirement bundles several independently testable capabilities:

- The requirement names distinct capabilities with their own consumers or data (e.g. identity, billing, notifications, reporting)
- Acceptance criteria cluster into groups that could ship and be verified separately
- One capability could be cut or replaced without rewriting the others' requirements

**Propose a capability map before writing any spec.** Small and reviewable, a module table plus a build order, not a project plan:

```markdown
# Capability Map: [Initiative Name]

| Module id | Responsibility | Depends on |
|---|---|---|
| identity | Accounts, sessions, SSO | - |
| billing | Plans, invoices, payments | identity |
| notifications | Email and webhook fan-out | identity |
| reporting | Usage dashboards | billing, notifications |

Build order: identity → billing, notifications → reporting
```

- **Stable module ids.** Kebab-case, chosen once, never renamed mid-initiative. Specs, plans, and downstream commands select work by these ids instead of guessing which spec is active.
- **Dependency direction, no cycles.** Arrows point one way. If two modules each need the other, they are one module.
- **Interfaces live at the boundary.** The map records that `billing` depends on `identity`; the contract between them belongs in the provider module's spec (see `api-and-interface-design` for designing it).

**The map needs a yes before any module spec.** It is the one early check, because a wrong split is expensive and reviewing ten lines is not.

**Then recurse per module.** Run Specify → Plan → Implement for each module in dependency order. Each module gets its own spec, scoped to that module's objective, boundaries, and success criteria, and its own single approval. Save the approved map as `memories/specs/capability-map.md` and each module's spec beside it, named by module id (`memories/specs/identity.md`, `memories/specs/billing.md`). The map, not filename guessing, is the index of what exists.

### Phase 1: Specify

If the draft already has a `## Confirmed goal`, work from it and do not reopen it. For a clear request, ask up to three clarifying questions. If it takes more than that, return the request for an interview.

**Surface assumptions immediately.** Before writing any spec content, list what you're assuming:

```
ASSUMPTIONS I'M MAKING:
1. This is a web application (not native mobile)
2. Authentication uses session-based cookies (not JWT)
3. The database is PostgreSQL (based on existing Prisma schema)
4. We're targeting modern browsers only (no IE11)
→ Correct me now or I'll proceed with these.
```

Don't silently fill in ambiguous requirements. The spec's entire purpose is to surface misunderstandings *before* code gets written: assumptions are the most dangerous form of misunderstanding.

**Write a spec document covering these six core areas:**

1. **Objective**: What are we building and why? Who is the user? What does success look like?

2. **Commands**: Full executable commands with flags, not just tool names.
   ```
   Build: npm run build
   Test: npm test -- --coverage
   Lint: npm run lint -- --fix
   Dev: npm run dev
   ```

3. **Project Structure**: Where source code lives, where tests go, where docs belong.
   ```
   src/           → Application source code
   src/components → React components
   src/lib        → Shared utilities
   tests/         → Unit and integration tests
   e2e/           → End-to-end tests
   docs/          → Documentation
   ```

4. **Code Style**: One real code snippet showing your style beats three paragraphs describing it. Include naming conventions, formatting rules, and examples of good output.

5. **Testing Strategy**: What framework, where tests live, coverage expectations, which test levels for which concerns.

6. **Boundaries**: Three-tier system:
   - **Always do:** Run the checks that fit the change, follow naming conventions, validate inputs
   - **Ask first:** Database schema changes, adding dependencies, changing CI config
   - **Never do:** Commit secrets, edit vendor directories, remove failing tests without approval

**Spec template:**

```markdown
# Spec: [Project/Feature Name], V[N]

Status: draft
Risk: HIGH | NORMAL
Area: [folders or parts of the app this covers]

## Confirmed goal
[From the interview, in the developer's own words. Leave out if there was no interview.]

## Objective
[What we're building and why. User stories or acceptance criteria.]

## Tech Stack
[Framework, language, key dependencies with versions]

## Commands
[Build, test, lint, dev - full commands]

## Project Structure
[Directory layout with descriptions]

## Code Style
[Example snippet + key conventions]

## Testing Strategy
[Framework, test locations, coverage requirements, test levels]

## Boundaries
- Always: [...]
- Ask first: [...]
- Never: [...]

## Success Criteria
[How we'll know this is done - specific, testable conditions]

## Out of Scope (Deferred)
[Ideas explicitly excluded from this version - the V2 backlog. One line each: what, and why it's deferred.]

## Open Questions
[Anything unresolved that needs human input]

## Plan
[Approach, ordered briefs, checkpoints and risks. See planning-and-task-breakdown.]
```

**Where it lives.** Save the spec as `memories/specs/[feature].md`, from `.ai-core/templates/spec.md`. Status moves from `draft` to `approved` to `built`, or to `replaced`. Only the developer's approval makes a spec approved, and a script records it.

**For interface work,** the design direction in `DESIGN.md` is part of the same package. Choose references from recent.design before presenting the plan, not after.

**Reframe instructions as success criteria.** When receiving vague requirements, translate them into concrete conditions:

```
REQUIREMENT: "Make the dashboard faster"

REFRAMED SUCCESS CRITERIA:
- Dashboard LCP < 2.5s on 4G connection
- Initial data load completes in < 500ms
- No layout shift during load (CLS < 0.1)
→ Are these the right targets?
```

This lets you loop, retry, and problem-solve toward a clear goal rather than guessing what "faster" means.

### Phase 2: Plan

Go straight on to the plan, in the same turn. Follow `planning-and-task-breakdown` for the dependency map, slicing, sizing and brief format. It writes the `## Plan` section of the spec and one brief per task in `memories/briefs/`.

### Phase 3: Approval

Present the package once, briefly:

1. What will be built, in a few lines, and what is out of scope.
2. The ordered list of tasks, with the risk of each.
3. Assumptions and open questions.
4. Links to the spec and briefs.

Then wait. Only a clear yes is approval. The orchestrator records it with `scripts/state.ps1 approve`, which asks the developer to confirm. **Do not write code before that.**

### Phase 4: Implement

Execute tasks one at a time following `skills/incremental-implementation/SKILL.md` (`incremental-implementation`) and `skills/test-driven-development/SKILL.md` (`test-driven-development`). Use `skills/context-engineering/SKILL.md` (`context-engineering`) to load the right spec sections and source files at each step rather than flooding the agent with the entire spec.

## Keeping the Spec True

- **An approved spec is not edited quietly.** If a decision or the scope changes, write a follow-up spec and get it approved. A hook blocks direct edits.
- **If the spec and the code disagree, stop and report it.** The spec says what the product should do. Tests and code show what it does now. The developer picks.
- **Commit the spec** with the code it describes.

## Spec Evolution: V1 Scoping and Follow-Up Changes

A spec describes one version of the work. New ideas and post-ship changes don't expand it: they queue behind it.

### Scope each version explicitly

Label the spec with the version it describes, in the title (`# Spec: Invoice Pipeline, V1`). The label makes "that's a V2 idea" an objective call rather than a judgment made mid-build.

During Specify, ideas that won't make this version go under **Out of Scope (Deferred)**: captured, not lost. This makes the V1 boundary enforceable: during implementation, anything not in the spec's requirements is out, even if it's written in the same file under Deferred. When an idea arrives mid-build, park it in the Deferred list and keep going; re-scoping happens between versions, not during one.

### Follow-up changes get a follow-up spec

Once a spec has shipped, a new requirement (swapping the storage engine, replacing a manual step with OCR, promoting a deferred V2 item) gets its own small spec rather than a hand-edit of the shipped one. A follow-up spec covers only what changes:

```markdown
# Spec: [Feature], [Change Name]

Status: draft
Risk: HIGH | NORMAL
Changes: memories/specs/[original].md

## Objective
[The change and why. Which deferred item or new requirement this implements.]

## Current Behavior
[What exists today - link the relevant section of the original spec.]

## New Behavior
[What will be true after the change.]

## Success Criteria
[Specific, testable conditions - including what must NOT change.]

## Boundaries
[Only deltas from the original spec's boundaries; everything else inherits.]
```

Save it beside the original (such as `memories/specs/invoices-postgres.md`) and take it through the same single approval. Keep one change per follow-up spec, so each plan stays small.

When it ships, it becomes `built`. If it replaces the original completely, the original becomes `replaced`. Otherwise both stand, and the `Changes:` line links them.

## Common Rationalizations

| Rationalization | Reality |
|---|---|
| "This is simple, I don't need a spec" | Simple tasks don't need *long* specs, but they still need acceptance criteria. A two-line spec is fine. |
| "They approved the idea, so I can start" | Approval covers the written spec and plan. Until then nothing is built. |
| "I'll write the spec after I code it" | That's documentation, not specification. The spec's value is in forcing clarity *before* code. |
| "The spec will slow us down" | A 15-minute spec prevents hours of rework. Waterfall in 15 minutes beats debugging in 15 hours. |
| "Requirements will change anyway" | Then write a follow-up spec. The first one still records what was agreed. |
| "The user knows what they want" | Even clear requests have implicit assumptions. The spec surfaces those assumptions. |
| "This idea is good, I'll fold it into the current spec" | Mid-build scope growth is how V1 slips. Park it under Out of Scope (Deferred): captured without expanding the current cycle. |
| "The feature already has a spec, I'll just edit it for the change" | A shipped spec describes what exists. A follow-up spec keeps the change reviewable on its own. |
| "It's one big feature; splitting it is overhead" | If acceptance criteria cluster into independently testable groups, a monolithic spec forces every downstream task to reason over the whole contract. A ten-line capability map is the cheap alternative. |
| "I'll decompose during planning" | Planning slices tasks within a spec. By then the oversized artifact already exists: module boundaries and dependency direction must be decided before the spec is written, not after. |

## Red Flags

- Starting to write code without any written requirements
- Asking "should I just start building?" before clarifying what "done" means
- Implementing features not mentioned in any spec or task list
- Making architectural decisions without documenting them
- Skipping the spec because "it's obvious what to build"
- V1 requirements growing mid-implementation as new ideas get written straight into the spec
- Changing a shipped feature with no spec for the change because "the feature already has one"
- Starting code before the developer approves the package, or asking for approval twice
- One spec whose requirements span several independently testable capabilities
- Module boundaries or build order decided implicitly during implementation because no capability map was approved up front

## Verification

Before proceeding to implementation, confirm:

- [ ] The spec covers all six core areas (a follow-up spec covers only what changes: at least objective, success criteria and boundaries)
- [ ] The developer approved the spec and plan together, and the script recorded it
- [ ] Success criteria are specific and testable
- [ ] Boundaries (Always/Ask First/Never) are defined
- [ ] The spec is in `memories/specs/`, and each task has a brief in `memories/briefs/`
- [ ] Ideas cut from this version are captured under Out of Scope (Deferred), not silently dropped or silently included
- [ ] If this is a change to a shipped spec, it is a follow-up spec that links to the original
- [ ] If the request bundles several independently testable capabilities, a capability map (module ids, dependency direction, build order) was approved before any module spec was written
- [ ] Every module spec traces to a module id in the approved map
