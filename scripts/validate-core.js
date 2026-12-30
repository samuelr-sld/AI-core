#!/usr/bin/env node
/**
 * Checks what is specific to this core. validate-skills.js and
 * validate-reference-links.js cover the general skill rules.
 *
 * Exit codes: 0 = all clear, 1 = one or more problems.
 */
'use strict';

const fs = require('fs');
const path = require('path');
const { frontmatterYamlErrors, parseFrontmatter } = require('./lib/skill-lint');

const ROOT = path.resolve(__dirname, '..');
const read = (file) => fs.readFileSync(path.join(ROOT, file), 'utf8');
const list = (dir) => fs.readdirSync(path.join(ROOT, dir), { recursive: true })
  .map((f) => path.join(dir, f).split(path.sep).join('/'))
  .filter((f) => fs.statSync(path.join(ROOT, f)).isFile());
const problems = [];
const check = (ok, message) => { if (!ok) problems.push(message); };

const skills = fs.readdirSync(path.join(ROOT, 'skills'));
const agents = list('agents').map((f) => path.basename(f, '.md'));
const commands = fs.readdirSync(path.join(ROOT, 'commands'));

// The roster the plan agreed on, with the model and effort level for each role.
const ROSTER = {
  orchestrator: 'sonnet medium',
  researcher: 'haiku low',
  writer: 'sonnet low',
  architect: 'opus low',
  frontend: 'sonnet medium',
  backend: 'sonnet medium',
  fixer: 'sonnet medium',
  tester: 'sonnet medium',
  reviewer: 'sonnet high',
  runner: 'haiku low',
  'security-auditor': 'opus high',
  'accessibility-auditor': 'sonnet medium',
  'performance-auditor': 'sonnet medium',
};
check(skills.length === 26, `expected 26 skills, found ${skills.length}`);
check(agents.sort().join() === Object.keys(ROSTER).sort().join(), `agents do not match the plan: ${agents.join(', ')}`);
for (const [name, setup] of Object.entries(ROSTER)) {
  const [model, effort] = setup.split(' ');
  if (!agents.includes(name)) continue;
  const text = read(`agents/${name}.md`);
  check(new RegExp(`^model: ${model}$`, 'm').test(text), `agents/${name}.md should use ${model}`);
  check(new RegExp(`^effort: ${effort}$`, 'm').test(text), `agents/${name}.md should use ${effort} effort`);
  // Read-only agents must not be handed write tools, and only the main session starts agents.
  if (['reviewer', 'security-auditor'].includes(name)) check(!/^tools:.*\b(Edit|Write|Agent)\b/m.test(text) && /^tools:/m.test(text), `agents/${name}.md must list read-only tools`);
  if (/^(accessibility|performance)-auditor$/.test(name)) check(/^disallowedTools:.*Edit.*Write/m.test(text), `agents/${name}.md must refuse Edit and Write`);
}

for (const name of commands) {
  const text = read(`commands/${name}/SKILL.md`);
  check(name.startsWith('core-') && parseFrontmatter(text)?.name === name, `commands/${name} needs the core- prefix and a matching name`);
  check(parseFrontmatter(text)?.description, `commands/${name} needs a description`);
  check(/^disable-model-invocation: true$/m.test(text), `commands/${name} must be started by the developer only`);
  for (const error of frontmatterYamlErrors(text)) problems.push(`commands/${name}: ${error}`);
}

// Every skill can be reached: from the orchestrator's map and from the routing skill.
const routing = read('skills/using-agent-skills/SKILL.md');
const orchestrator = read('agents/orchestrator.md');
for (const skill of skills) {
  if (skill === 'using-agent-skills') continue;
  check(orchestrator.includes(skill), `agents/orchestrator.md never routes to ${skill}`);
  check(routing.includes(skill), `using-agent-skills never routes to ${skill}`);
}

const text = [...list('skills'), ...list('agents'), ...list('commands'), ...list('references'), ...list('templates'), 'CLAUDE.md', 'README.md'].filter((f) => fs.existsSync(path.join(ROOT, f)) && /\.md$/.test(f));
// Wording from the original that this core replaced. One leftover brings the old behaviour back.
const OLD = [
  [/tasks\/(plan|todo)\.md|(?<!memories\/specs\/)\bSPEC(-[\w<>-]+)?\.md|docs\/(ideas|intent|decisions)\//, 'an old artifact path (use memories/)'],
  [/(?<![\w/-])\/(build|spec|plan|test|review|ship|constraints|a11y|webperf|code-simplify)\b(?=[`\s,.)])/, 'an old command name (use core-)'],
  [/\b(code-reviewer|test-engineer|web-performance-auditor)\b/, 'an old agent name'],
  [/visual tweak|-(Stage|Lane) tweak/i, 'the removed tweak lane (use small, or -Stage quick)'],
  [/WCAG 2\.1/, 'WCAG 2.1 (use 2.2)'],
  [/subtle gradients|Realistic placeholder content|STOP YOUR TURN/i, 'a replaced rule'],
];
for (const file of text) {
  read(file).split('\n').forEach((line, i) => {
    for (const [pattern, what] of OLD) if (pattern.test(line)) problems.push(`${file}:${i + 1} still has ${what}: ${line.trim().slice(0, 80)}`);
    for (const [, name] of line.matchAll(/\/(core-[a-z0-9]+)\b/g)) check(commands.includes(name) || name === 'core-test', `${file}:${i + 1} names a command that does not exist: /${name}`);
    for (const [, name] of line.matchAll(/`([a-z][\w-]+)` agent\b/g)) check(agents.includes(name) || name === 'Explore', `${file}:${i + 1} names an agent that does not exist: ${name}`);
  });
}

// The floor guard is documented in the skill and shipped as a script. They must be the same code.
const documented = read('skills/constraint-driven-development/references/floor-guard.md').match(/```js\n([\s\S]*?)```/)[1];
check(documented === read('scripts/floor-guard.mjs'), 'scripts/floor-guard.mjs differs from the copy in floor-guard.md');

// Windows PowerShell 5.1 misreads anything but plain ASCII in a script without a byte order mark.
for (const file of [...list('scripts'), ...list('hooks'), ...list('skills')].filter((f) => f.endsWith('.ps1'))) check(/^[\x00-\x7F]*$/.test(read(file)), `${file} has characters that Windows PowerShell 5.1 misreads`);

for (const p of problems) console.log(`  FAIL  ${p}`);
console.log(`${skills.length} skills, ${agents.length} agents, ${commands.length} commands, ${text.length} documents: ${problems.length ? `${problems.length} problem(s)` : 'all clear'}`);
process.exit(problems.length ? 1 : 0);
