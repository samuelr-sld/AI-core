# AI Core

A portable set of rules, skills, agents and checks for building production software with Claude Code. Instructions guide the agents. Scripts, hooks and CI stop them when an instruction is missed.

## AI Core Workflow
You talk to one agent, the orchestrator. It gives each request the lightest lane that is safe.

```mermaid
flowchart LR
    A[You ask the orchestrator] --> T["<b>Visual tweak</b><br/>Font, colour, spacing, animation timing<br/>Orchestrator edits"]
    A --> U["<b>Chore</b><br/>Search, renames, typos<br/>Runner"]
    A --> W["<b>Small change</b><br/>A clear, contained fix<br/>Worker, then tester"]
    A --> S["<b>Full</b><br/>Features, unclear or high risk<br/>Architect plans"]
    S -->|you approve the plan| D[Workers, tester, reviewer]
    T & U & W & D --> R{You review}
    R -->|approved| M[Commit and merge]
```

If a check fails, the work goes back to be fixed. After three failed attempts it stops and you get a report. If you ask for changes, only those points are revised.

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

## Core Evolution

Setting up a project adds the files below. They fill up as you work, so each new session starts with what earlier ones planned, decided and learned.

| File or folder | What it does | Who updates it |
|---|---|---|
| `memories/INDEX.md` | Lists every spec, brief, decision and lesson in one line each. Agents read it first and open only what they need | A script |
| `memories/STATE.md` | Tracks the current task: its lane, your approval and the failed attempts | A script |
| `memories/specs/` | Describes what to build and what is out of scope. You approve a spec before any code is written | Architect |
| `memories/briefs/` | Splits the work into tasks, one file each. A worker builds from one brief at a time | Architect, or the orchestrator for small changes |
| `memories/decisions/` | Records what was chosen and why, so settled questions stay settled | Architect |
| `memories/lessons/` | Records each mistake and the rule that prevents it. A lesson that comes up twice is suggested as a permanent rule | Orchestrator |
| `CONSTRAINTS.md` | Sets the quality bar. Agents may not lower it to make a change pass | You, through `/core-constraints` |
| `DESIGN.md` | Sets the look: type, colour, spacing and motion. Added when the first new screen is planned | Frontend |
| `.ai-core/` | Holds the project's own copy of the check scripts, commit hooks and templates | `new-project.ps1 -Update` |

### Choosing your project's checks

Most projects need no setup. The core finds the format, lint, type, test and build commands in `package.json` or `pyproject.toml`.

To use a different command, set it in `.ai-core/checks.json`:

| Value | What happens |
|---|---|
| `null` | The core finds the command itself |
| `""` | That check is turned off |
| `"npx eslint {code}"` | Your command runs. `{code}` becomes the changed JavaScript and TypeScript files, `{py}` the changed Python files, and `{files}` all changed files |

## Customizing the Core

You can change the core's rules, skills, agents, hooks and scripts to suit how you work. You do not need this section to use the core in a project.

1. Edit the files in this repository.
2. Run the checks that match your change, from the table below.
3. Start a new Claude Code session. The installed core links to this folder, so your edits apply to every project.
4. If you changed a script, run `new-project.ps1 -Path <project> -Update` for each project, because projects keep their own copy.

Run these from the top folder of this repository:

| Command | What it does | When to run it |
|---|---|---|
| `node scripts/sync-shared-references.js` | Copies the shared checklists into the skills that use them | After editing `references/` |
| `node scripts/validate-core.js` | Checks that the core's files are complete and fit together | After any edit |
| `node scripts/validate-skills.js` | Checks that skill and agent files are well formed | After editing `skills/` or `agents/` |
| `node scripts/run-evals.js --min-rank1 95` | Checks that sample requests still match the right skill | After adding a skill or changing its description |
| `node --test scripts/core-test.mjs` | Tests the guardrails, such as blocking pushes to main. Takes about two minutes | After editing `hooks/`, `scripts/` or `templates/` |
| `node scripts/run-evals.js --behavioral <skill>` | Has Claude try one skill on sample tasks and grades the result. Uses your Claude usage | After a big change to how a skill works |

## Known limits

- The guard reads shell commands as text, so a command that hides its meaning can get past it. CI and branch protection are the backstop.
- The secret scan uses a short list of patterns.
- The lane check errs on the side of caution. A file with `billing` in its path needs the full lane, even for a small logic change. Style-only edits are exempt.

## Credits

The skills, checklists, evals and several scripts are adapted from [addyosmani/agent-skills](https://github.com/addyosmani/agent-skills) 0.6.21 (commit `702dac3`), MIT licence. See [licenses/agent-skills-LICENSE](licenses/agent-skills-LICENSE). Main changes: lanes and check budget, `memories/` for specs and briefs, one approval per feature, house style, authorship rules, and PowerShell in place of Bash.
