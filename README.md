# AI Core

A portable set of rules, skills, agents and checks for building production software with Claude Code. Instructions guide the agents. Scripts, hooks and CI stop them when an instruction is missed.

## AI Core Workflow
You talk to one agent, the orchestrator. It gives each request the lightest lane that is safe.

```mermaid
%%{init: {"flowchart": {"rankSpacing": 30}}}%%
flowchart LR
    A[Request<br/>Sonnet, medium] --> D[Write the spec<br/>Haiku and Sonnet, low]
    D --> P[Check and plan<br/>Opus, low]
    P -->|approve| B[Build<br/>Sonnet, medium]
    B --> V[Verify<br/>Sonnet, medium]
    V --> G[Agent review<br/>Sonnet, high]
    G -->|approve push| C[Pull request and CI]
    C --> R[You merge]
    V <-->|fail| F[Fix<br/>Sonnet, medium]
    C -->|fail| F
```

The chart shows the full path, with the model and effort level for each step. Smaller jobs skip the plan and the agent review. The orchestrator picks one of three lanes:

- **Chore:** search, renames and typos. The runner does it.
- **Small change:** a bug fix or minor change in any file, including fonts, colours, spacing and configuration. The fixer makes it and checks it, or passes it to the architect if it turns out to be complex. The orchestrator makes style-only edits itself, because starting an agent would cost more than the edit.
- **Full:** features, unclear requests and anything high risk. It takes every step in the chart.

Good to know:

- If the agent review finds a blocking issue, the work goes back to fix and is verified again.
- A new feature starts with a spec. The researcher looks up only the facts it needs, the writer drafts it, and the architect checks it before you read it.
- You approve the plan once. Tasks are then built and verified one at a time, and the agent review happens once at the end. Large features are planned one phase at a time.
- Once everything passes on your machine, you approve the push once. The orchestrator opens the pull request and watches GitHub's checks.
- If a check fails there, the fixer repairs it, everything is tested again, and the fix is pushed to the same branch. What failed is saved as a lesson.
- After three failed attempts, work stops and you get a report. Failures on GitHub get their own count of three.
- If you ask for changes, only those points are revised.
- Only you merge.
- A script moves a change to the full lane if it touches a sensitive area, such as payments or sign-in.

### Models and effort

Effort is how much a model thinks before it acts. Higher levels are more careful but use more of your Claude usage, so only review and security run on high.

| Agent | Model | Effort | Job |
|---|---|---|---|
| Orchestrator | Sonnet | Medium | Talks with you, picks the lane, makes style-only edits, opens pull requests and watches CI |
| Researcher | Haiku | Low | Reads docs and saves a page of facts |
| Writer | Sonnet | Low | Writes the spec from your goal and the facts |
| Architect | Opus | Low | Checks the spec, then writes the plan and tasks |
| Frontend, backend | Sonnet | Medium | Build and fix. Frontend also designs banners, slides and logos |
| Fixer | Sonnet | Medium | Small changes, bug fixes and CI failures, start to finish |
| Tester | Sonnet | Medium | Verifies the work |
| Reviewer | Sonnet, or Opus for high-risk work | High | Reviews the whole change |
| Runner | Haiku | Low | Searches, renames, typos |
| Security auditor | Opus | High | Checks high-risk changes and releases |
| Accessibility and performance auditors | Sonnet | Medium | Run when needed |

To change a level, edit `effort` in the agent's file in `agents/` and the matching line in `scripts/validate-core.js`. The choices are `low`, `medium`, `high`, `xhigh` and `max`.

The orchestrator is the exception. It runs as your main session, so it uses the session's level, which is medium unless you change it with `/effort`.

## Set up

Needs Windows PowerShell 5.1 or later, Git, Node 24 and Claude Code. Opening pull requests and watching checks also needs the GitHub CLI (`gh`), signed in.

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

To make plain `claude` start the orchestrator in every project, add `"agent": "orchestrator"` to `~/.claude/settings.json`. `claude --agent claude` then starts normal Claude Code.

`install.ps1 -Uninstall` takes it out again. `new-project.ps1 -Path <project> -Update` refreshes a project's copied scripts.

After installing, the guard applies to every Claude Code session on the machine. It asks before pushes, except to a branch you already approved for the current task, and before destructive commands, and refuses pushes to main. The limits on which files an agent may edit apply only to this core's agents.

## Commands

You do not need commands for everyday work. Describe what you want, and the orchestrator picks the steps. Use a command when you want to start a certain step yourself.

They all start with `core-`, so they do not clash with commands from Claude Code or other plugins.

| Command | What it does | When to use it |
|---|---|---|
| `/core-spec <what to build>` | Writes the spec, the plan and the tasks, then asks for your approval | Starting a feature |
| `/core-plan` | Splits a draft spec into ordered tasks, then asks for your approval | You already have a draft spec, or want a new plan |
| `/core-build` | Builds and tests the next approved task. `/core-build auto` does all the remaining tasks, the agent review, the pull request and CI | After approving a plan |
| `/core-test` | Tests the current change, or writes a failing test that shows a bug | You found a bug, or want more testing |
| `/core-review` | Reviews the current change and blocks only on what matters | Before you merge |
| `/core-simplify` | Makes working code easier to read without changing what it does | The code works but is hard to follow |
| `/core-ship` | Checks a release for quality, security and test gaps, then recommends go or no-go. It never publishes anything | Before a release |
| `/core-constraints` | Sets up the project's quality bar in `CONSTRAINTS.md` | Starting a project, or changing its standards |
| `/core-a11y` | Checks a screen for accessibility problems | After building a new screen |
| `/core-webperf` | Finds the cause of a slow screen | Something is measurably slow |

For a new feature, the usual order is `/core-spec`, then `/core-build auto`. You only need `/core-plan` if the spec was written separately.

## What is inside

| Folder | Holds |
|---|---|
| `CLAUDE.md` | Rules every agent follows |
| `agents/` | Orchestrator, researcher, writer, architect, frontend, backend, fixer, tester, reviewer, runner and three auditors |
| `skills/` | 26 skills, loaded only when needed |
| `commands/` | Ten slash commands, explained in [Commands](#commands) |
| `hooks/` | Guard, end-of-turn check, docs cache |
| `scripts/` | Lane check, check picker, CI watcher, approvals and attempt counter, house style, secrets, authorship, setup |
| `templates/` | Files for a new project, including commit hooks and CI |
| `references/` | Checklists. `sync-shared-references.js` copies them into the skills that use them |
| `evals/` | Test cases for the skills |

## Core Evolution

Setting up a project adds the files below. They fill up as you work, so each new session starts with what earlier ones planned, decided and learned.

| File or folder | What it does | Who updates it |
|---|---|---|
| `memories/INDEX.md` | Lists every spec, brief, decision and lesson in one line each. Agents read it first and open only what they need | A script |
| `memories/STATE.md` | Tracks the current task: its lane, your approvals and the failed attempts, on your machine and on GitHub | A script |
| `memories/specs/` | Describes what to build and what is out of scope. You approve a spec before any code is written | Writer, then the architect adds the plan |
| `memories/research/` | Holds the facts a spec relies on, with sources | Researcher |
| `memories/briefs/` | Splits the work into tasks, one file each. A worker builds from one brief at a time | Architect |
| `memories/decisions/` | Records what was chosen and why, so settled questions stay settled | Architect |
| `memories/lessons/` | Records each mistake, including CI failures, and the rule that prevents it. A lesson that comes up twice is suggested as a permanent rule | Orchestrator |
| `CONSTRAINTS.md` | Sets the quality bar. Agents may not lower it to make a change pass | You, through `/core-constraints` |
| `DESIGN.md` | Sets the look: type, colour, spacing and motion, plus the interface and motion non-negotiables. Added when the first new screen is planned | Frontend |
| `.ai-core/` | Holds the project's own copy of the check scripts, commit hooks and templates | `new-project.ps1 -Update` |

### Choosing your project's checks

Most projects need no setup. The core finds the format, lint, type, test and build commands in `package.json` or `pyproject.toml`.

To use a different command, set it in `.ai-core/checks.json`:

| Value | What happens |
|---|---|
| `null` | The core finds the command itself |
| `""` | That check is turned off |
| `"npx eslint {code}"` | Your command runs. `{code}` becomes the changed JavaScript and TypeScript files, `{py}` the changed Python files, and `{files}` all changed files |

### Design library

The `frontend-ui-engineering` skill includes searchable tables of interface styles, colour palettes, font pairings, logo styles and slide structures, plus short guides for banners, slides and logos. Ask for what you want, such as "suggest a palette for a clinic app". Entries that rely on gradients or glows were left out.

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

The design library's tables are adapted from [nextlevelbuilder/ui-ux-pro-max-skill](https://github.com/nextlevelbuilder/ui-ux-pro-max-skill) 2.15.0, MIT licence. See [licenses/ui-ux-pro-max-LICENSE](licenses/ui-ux-pro-max-LICENSE). Main changes: fewer columns, no gradient or glow entries, a new search script, and rewritten guides.
