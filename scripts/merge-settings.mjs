// Adds or removes the core's entries in a Claude Code settings.json and keeps everything else as it was.
//   node merge-settings.mjs add|remove <settings.json> <core folder>
import { readFileSync, writeFileSync, existsSync } from 'node:fs';

const [action, file, coreArg] = process.argv.slice(2);
if (!['add', 'remove'].includes(action) || !file || !coreArg) { console.error('usage: merge-settings.mjs add|remove <settings.json> <core folder>'); process.exit(2); }
const core = coreArg.replaceAll('\\', '/').replace(/\/$/, '');
const settings = existsSync(file) ? JSON.parse(readFileSync(file, 'utf8').replace(/^\uFEFF/, '')) : {};

const run = (script, extra = '') => `powershell -NoProfile -ExecutionPolicy Bypass -File "${core}/hooks/${script}"${extra}`;
const hook = (command, timeout, matcher) => ({ ...(matcher && { matcher }), hooks: [{ type: 'command', command, timeout }] });
const hooks = {
  PreToolUse: [hook(run('guard.ps1'), 30, 'Bash|PowerShell|Edit|Write|NotebookEdit|Agent'), hook(run('docs-cache.ps1', ' -Phase pre'), 15, 'WebFetch')],
  PostToolUse: [hook(run('docs-cache.ps1', ' -Phase post'), 15, 'WebFetch')],
  Stop: [hook(run('end-of-turn.ps1'), 180)],
  SubagentStop: [hook(run('end-of-turn.ps1'), 180)],
};
const deny = ['Read(**/.env)', 'Read(**/.env.local)', 'Read(**/.env.production)', 'Read(**/.env.development)'];
// Approving a plan and resetting attempts still ask: the guard hook wins over an allow rule.
const allow = ['Bash(powershell -NoProfile -ExecutionPolicy Bypass -File .ai-core/scripts/*)'];

// Drop the core's own entries first, so adding twice changes nothing.
const isCore = (command = '') => command.replaceAll('\\', '/').includes(`${core}/hooks/`);
for (const [event, list] of Object.entries(settings.hooks ?? {})) {
  const left = list.map((g) => ({ ...g, hooks: (g.hooks ?? []).filter((h) => !isCore(h.command)) })).filter((g) => g.hooks.length);
  if (left.length) settings.hooks[event] = left; else delete settings.hooks[event];
}
if (settings.hooks && !Object.keys(settings.hooks).length) delete settings.hooks;

if (action === 'add') {
  settings.hooks ??= {};
  for (const [event, list] of Object.entries(hooks)) settings.hooks[event] = [...(settings.hooks[event] ?? []), ...list];
  settings.permissions ??= {};
  for (const [key, rules] of Object.entries({ allow, deny })) settings.permissions[key] = [...new Set([...(settings.permissions[key] ?? []), ...rules])];
  settings.attribution = { ...settings.attribution, commit: '', pr: '' };
} else if (settings.permissions) {
  for (const [key, rules] of Object.entries({ allow, deny })) {
    if (!settings.permissions[key]) continue;
    settings.permissions[key] = settings.permissions[key].filter((r) => !rules.includes(r));
    if (!settings.permissions[key].length) delete settings.permissions[key];
  }
  if (!Object.keys(settings.permissions).length) delete settings.permissions;
}
if (action === 'remove' && settings.agent === 'orchestrator') delete settings.agent;
writeFileSync(file, JSON.stringify(settings, null, 2) + '\n');
