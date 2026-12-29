# AI Core

A portable set of rules, skills, agents and checks for building production software with Claude Code. Instructions guide the agents. Scripts, hooks and CI stop them when an instruction is missed.

## How work flows

You talk to one agent, the orchestrator. It gives each request the lightest lane that is safe.

```mermaid
flowchart TD
    A[Your request] --> B["Orchestrator reads memories/"]
    B --> C{Lightest safe lane}

    C -->|"Visual tweak: font, colour, spacing, animation timing"| T[Orchestrator edits]
    T --> L[One quick check]
    L --> R

    C -->|"Chore: search, renames, typos"| U[Runner]
    U --> R

    C -->|"Small change: a clear, contained fix"| W[Frontend or backend]
    W --> X[Tester]
    X -->|fails| W
    X -->|passes| R

    C -->|"Full: features, unclear requests, high risk"| I[Interview if vague]
    I --> S[Architect writes spec and briefs]
    S --> P{You approve the plan}
    P -->|changes| S
    P -->|yes| D[Frontend or backend builds one brief]
    D --> V[Tester]
    V -->|fails| D
    V -->|next brief| D
    V -->|all briefs pass| G["Full check, then reviewer (and security auditor if high risk)"]
    G -->|blocking issue| D
    G -->|passes| R

    R{You review}
    R -->|changes| Q[Revise only those points]
    Q --> R
    R -->|approved| H[Commit, then push when you say so]
    H --> M[CI and merge]
```

After three failed attempts, work stops and you get a report of what was tried. Lessons are saved to `memories/` as mistakes happen.

In the full lane you approve the spec and plan together, once. In every lane you review before anything is merged. A script compares each change with a list of sensitive areas and moves it to the full lane if it belongs there.

## Set up

Needs Windows PowerShell 5.1 or later, Git, Node 24 and Claude Code.

```powershell
# 1. See what would change in ~/.claude, then install
powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File scripts\install.ps1

# 2. Set up a project. Existing files are left alone
powershell -ExecutionPolicy Bypass -File scripts\new-project.ps1 -Path C:\work\my-app

# 3. Start
cd C:\work\my-app
claude --agent orchestrator
```

`install.ps1 -Uninstall` takes it out again. `new-project.ps1 -Path <project> -Update` refreshes a project's copied scripts.

After installing, the guard applies to every Claude Code session on the machine. It asks before pushes and destructive commands, and refuses pushes to main. The limits on which files an agent may edit apply only to this core's agents.

## What is inside

| Folder | Holds |
|---|---|
| `CLAUDE.md` | Rules every agent follows |
| `agents/` | Orchestrator, architect, frontend, backend, tester, reviewer, runner and three auditors |
| `skills/` | 26 skills, loaded only when needed |
| `commands/` | `/core-spec`, `/core-plan`, `/core-build`, `/core-test`, `/core-review`, `/core-simplify`, `/core-ship`, `/core-constraints`, `/core-a11y`, `/core-webperf` |
| `hooks/` | Guard, end-of-turn check, docs cache |
| `scripts/` | Lane check, check picker, attempt counter, house style, secrets, authorship, setup |
| `templates/` | Files for a new project, including commit hooks and CI |
| `references/` | Checklists. `sync-shared-references.js` copies them into the skills that use them |
| `evals/` | Test cases for the skills |

## In a project

```
memories/
  INDEX.md      one line per file, written by a script
  STATE.md      lane, approval and attempts, written by a script
  specs/        what to build
  briefs/       one file per task
  decisions/    what was chosen and why
  lessons/      mistakes and the rule that prevents them
.ai-core/       copied scripts, commit hooks and the project's check commands
CONSTRAINTS.md  the quality bar
DESIGN.md       the design direction, once there is one
```

The check picker finds the usual commands in `package.json` or `pyproject.toml`. For anything else, write them in `.ai-core/checks.json`. Placeholders: `{files}`, `{code}` and `{py}` for the changed files. A value of `""` turns a check off, and `null` means detect it.

## Changing the core

```powershell
node scripts/sync-shared-references.js       # after editing references/
node scripts/validate-core.js
node scripts/validate-skills.js
node scripts/run-evals.js --min-rank1 95     # free: does each request reach the right skill
node --test scripts/core-test.mjs            # guardrails, about two minutes
node scripts/run-evals.js --behavioral <skill>   # spends tokens
```

## Known limits

- The guard reads shell commands as text, so a command that hides its meaning can get past it. CI and branch protection are the backstop.
- The secret scan uses a short list of patterns.
- The lane check errs on the side of caution. A file with `billing` in its path needs the full lane, even for a small logic change. Style-only edits are exempt.

## Credits

The skills, checklists, evals and several scripts are adapted from [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) 0.6.21 (commit `702dac3`), MIT licence. See [licenses/agent-skills-LICENSE](licenses/agent-skills-LICENSE). Main changes: lanes and check budget, `memories/` for specs and briefs, one approval per feature, house style, authorship rules, and PowerShell in place of Bash.
