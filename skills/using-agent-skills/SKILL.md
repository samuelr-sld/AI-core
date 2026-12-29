---
name: using-agent-skills
description: Discovers and invokes agent skills. Use when starting a session, or when you need to decide which skill or workflow applies to the piece of work at hand. This is the meta-skill that governs how all other skills are discovered and invoked.
---

# Using Agent Skills

## Overview

This is the source for how work is routed. The orchestrator carries the same map in its own instructions, and the behaviours that apply to every agent live in `CLAUDE.md`. Use this skill when a session was started without the orchestrator, or when it is unclear which skill fits.

Two decisions, in this order: first the **lane**, which sets how much process applies, then the **skills**.

## Lane First

Take the lightest lane that is safe. When in doubt, take the heavier one.

| Lane | Applies to | Path | Developer checks |
|------|-----------|------|------------------|
| Visual tweak | Font, colour, spacing or animation timing, with no logic change or new package | Orchestrator only | Look at the result, then review before merge |
| Chore | Search, summaries, renames, typos | Runner | Review before merge |
| Small change | A clear, contained fix with normal risk | Worker, then tester | Review before merge |
| Full | Features, unclear requests, anything high risk | Architect, workers, tester, reviewer | Plan approval, then review before merge |

High risk covers authentication, secrets, payments, migrations, data deletion and personal data. The lane check script has the final say: a sensitive change in a lighter lane is blocked and moves to the full lane.

## Skill Discovery

```
Task arrives
    │
    ├── Don't know what is wanted yet? ──→ interview-me
    ├── Asked to explore a rough idea? ──→ idea-refine
    ├── New project/feature/big change? ──→ spec-driven-development
    ├── No quality bar written down? ──→ constraint-driven-development
    ├── Spec ready, need tasks? ──→ planning-and-task-breakdown
    ├── Implementing code? ──→ incremental-implementation
    │   ├── UI work? ──→ frontend-ui-engineering
    │   ├── API or contract work? ──→ api-and-interface-design
    │   ├── Need better context? ──→ context-engineering
    │   ├── Framework or library code? ──→ source-driven-development
    │   └── High risk / unfamiliar code? ──→ doubt-driven-development
    ├── Writing/running tests? ──→ test-driven-development
    │   └── Running UI? ──→ browser-testing-with-devtools
    ├── Something broke? ──→ debugging-and-error-recovery
    │   └── Then a failing test first ──→ test-driven-development
    ├── Reviewing code? ──→ code-review-and-quality
    │   ├── Too complex? ──→ code-simplification
    │   ├── Security concerns? ──→ security-and-hardening
    │   ├── Measured slowness? ──→ performance-optimization
    │   └── Accessibility concerns? ──→ accessibility-engineering
    ├── Committing/branching? ──→ git-workflow-and-versioning
    ├── CI/CD pipeline work? ──→ ci-cd-and-automation
    ├── Retiring/migrating? ──→ deprecation-and-migration
    ├── Recording a decision or docs? ──→ documentation-and-adrs
    ├── Adding logs/metrics/alerts? ──→ observability-and-instrumentation
    └── Releasing? ──→ shipping-and-launch
```

## Skill Rules

1. **Check for an applicable skill before starting work.** A visual tweak needs only the house style and the quick check.
2. **Skills are workflows, not suggestions.** Follow the steps in order, and do not skip verification.
3. **Several skills can apply.** Use the smallest set that covers the task.
4. **When in doubt, start with a spec.**
5. **These win over any skill:** the developer's words, then the approved spec, then `CLAUDE.md`.

## Lifecycle Sequence

For a complete feature:

```
1.  interview-me                → Only if the request is vague
2.  idea-refine                 → Only if asked to explore
3.  spec-driven-development     → What to build
4.  planning-and-task-breakdown → Briefs, then one approval for spec and plan
5.  context-engineering         → What each brief carries
6.  source-driven-development   → Official docs for the installed version
7.  incremental-implementation  → One brief at a time
8.  observability-and-instrumentation → During the build, for production features
9.  doubt-driven-development    → High-risk decisions only
10. test-driven-development     → Prove it works
11. code-review-and-quality     → Fresh-context review
12. code-simplification         → Only after a review note, as its own change
13. git-workflow-and-versioning → Local commits, one pull request after approval
14. documentation-and-adrs      → Decisions worth keeping
15. deprecation-and-migration   → When something is retired
16. shipping-and-launch         → Releases
```

Not every task needs every skill. A bug fix needs `debugging-and-error-recovery`, then `test-driven-development`.

The bar for every change is the Definition of Done. See `references/shared/definition-of-done.md`.
