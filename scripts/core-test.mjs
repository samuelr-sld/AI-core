// Runs the real scripts and hooks against temporary git projects.
//   node --test scripts/core-test.mjs
import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { spawn, spawnSync, execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, existsSync, rmSync, chmodSync, cpSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const CORE = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const WIN = process.platform === 'win32';
const PS = process.env.CORE_TEST_SHELL ?? (WIN ? 'powershell' : 'pwsh');
const DASH = String.fromCharCode(0x2014);
const BOT = 'Cla' + 'ude'; // split, so the authorship check does not flag this file
const made = [];
after(() => { for (const d of made) rmSync(d, { recursive: true, force: true, maxRetries: 5 }); });

const env = { ...process.env, GIT_CONFIG_GLOBAL: join(tmpdir(), 'no-such-config'), GIT_AUTHOR_NAME: 'Dev', GIT_AUTHOR_EMAIL: 'dev@example.com', GIT_COMMITTER_NAME: 'Dev', GIT_COMMITTER_EMAIL: 'dev@example.com' };
const git = (dir, ...args) => execFileSync('git', args, { cwd: dir, encoding: 'utf8', env, stdio: ['ignore', 'pipe', 'pipe'] }).trim();
function put(dir, files) {
  for (const [name, text] of Object.entries(files)) {
    mkdirSync(dirname(join(dir, name)), { recursive: true });
    writeFileSync(join(dir, name), text);
  }
}
function project(files = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'core-'));
  made.push(dir);
  git(dir, 'init', '-q', '-b', 'main');
  put(dir, { 'README.md': '# App\n', '.gitignore': '.ai-core/.cache/\nnode_modules/\n', ...files });
  git(dir, 'add', '-A'); git(dir, 'commit', '-qm', 'start');
  git(dir, 'checkout', '-qb', 'work');
  return dir;
}
function run(dir, file, args = [], { input, extra, from = CORE } = {}) {
  return new Promise((done) => {
    const p = spawn(PS, ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', join(from, file), ...args], { cwd: dir, env: { ...env, ...extra } });
    let out = '', err = '';
    p.stdout.on('data', (d) => (out += d)); p.stderr.on('data', (d) => (err += d));
    p.on('close', (code) => done({ code, out: out.trim(), err: err.trim() }));
    p.stdin.end(input ?? '');
  });
}
const state = (dir, ...a) => run(dir, 'scripts/state.ps1', a);
const start = (dir, lane, risk = 'NORMAL') => state(dir, 'start', '-Lane', lane, '-Feature', 'Thing', '-Risk', risk);
async function guard(dir, agent, tool, input, sub = agent !== 'orchestrator') {
  const r = await run(dir, 'hooks/guard.ps1', [], { input: JSON.stringify({ cwd: dir, hook_event_name: 'PreToolUse', tool_name: tool, tool_input: input, agent_type: agent || undefined, agent_id: sub && agent ? 'a1' : undefined }) });
  assert.equal(r.code, 0, r.err);
  return r.out ? JSON.parse(r.out).hookSpecificOutput : { permissionDecision: 'pass', permissionDecisionReason: '' };
}
const sh = async (dir, agent, command, tool = 'Bash') => (await guard(dir, agent, tool, { command })).permissionDecision;
const write = async (dir, agent, name, content = 'x\n') => (await guard(dir, agent, 'Write', { file_path: join(dir, name), content })).permissionDecision;

const brief = (risk = 'NORMAL') => `# Brief: One\n\nSpec: memories/specs/x.md\nAgent: backend\nDepends on: none\nRisk: ${risk}\n\n## Task\n\nDo it.\n\n## Acceptance\n\n- [ ] It works\n\n## Files\n\n- src/a.ts\n\n## Contract\n\nnone\n\n## Out of scope\n\n- The rest\n`;
const spec = (risk = 'NORMAL') => `# Spec: X, V1\n\nStatus: draft\nRisk: ${risk}\n\n## Plan\n\n1. [ ] memories/briefs/x-01.md: one\n`;
async function approved(risk = 'NORMAL') {
  const dir = project();
  await start(dir, 'full');
  put(dir, { 'memories/specs/x.md': spec(risk), 'memories/briefs/x-01.md': brief(risk) });
  const r = await state(dir, 'approve', '-Spec', 'memories/specs/x.md');
  assert.equal(r.code, 0, r.out);
  return dir;
}
const opts = { concurrency: 6 };

describe('lane check', opts, () => {
  const lane = (dir, ...a) => run(dir, 'scripts/lane-check.ps1', a);
  test('a font change on the login page stays a visual tweak', async () => {
    const dir = project({ 'src/LoginPage.tsx': 'export const A = () => <h1 className="text-lg font-sans">Log in</h1>;\n', 'src/a.css': 'h1 { font-size: 1rem }\n' });
    await start(dir, 'tweak');
    put(dir, { 'src/LoginPage.tsx': 'export const A = () => <h1 className="text-xl font-serif">Log in</h1>;\n', 'src/a.css': 'h1 { font-size: 2rem }\n' });
    const r = await lane(dir); assert.equal(r.code, 0, r.out);
  });
  test('animation timing is visual', async () => {
    const dir = project({ 'src/Card.tsx': 'const t = {\n  duration: 0.3,\n  ease: "easeIn",\n};\n' });
    await start(dir, 'tweak');
    put(dir, { 'src/Card.tsx': 'const t = {\n  duration: 0.15,\n  ease: "easeOut",\n};\n' });
    const r = await lane(dir); assert.equal(r.code, 0, r.out);
  });
  test('a logic change is not a tweak', async () => {
    const dir = project({ 'src/Card.tsx': 'if (count > 3) hide();\n' });
    await start(dir, 'tweak');
    put(dir, { 'src/Card.tsx': 'if (count > 9) hide();\n' });
    const r = await lane(dir); assert.equal(r.code, 1); assert.match(r.out, /small change lane/);
  });
  test('a new package is not a tweak', async () => {
    const dir = project({ 'package.json': '{}\n' });
    await start(dir, 'tweak'); put(dir, { 'package.json': '{ "dependencies": { "x": "1" } }\n' });
    assert.equal((await lane(dir)).code, 1);
  });
  for (const [kind, name, text] of [
    ['authentication', 'src/authService.ts', 'export const a = 1;\n'], ['authentication', 'src/user.ts', 'const ok = await verifyIdToken(t);\n'],
    ['secrets', 'src/config.ts', 'const k = process.env.STRIPE_SECRET;\n'], ['payments', 'src/checkout/total.ts', 'x\n'],
    ['migrations', 'db/migrations/001.ts', 'x\n'], ['migrations', 'src/db.ts', 'run("ALTER TABLE users ADD x int");\n'],
    ['data deletion', 'src/clean.ts', 'await prisma.task.deleteMany({});\n'], ['personal data', 'src/user.ts', 'interface U { dateOfBirth: string }\n'],
  ]) test(`${kind} in ${name} leaves the small lane`, async () => {
    const dir = project(); await start(dir, 'small'); put(dir, { [name]: text });
    const r = await lane(dir); assert.equal(r.code, 1); assert.match(r.out, new RegExp(`\\[${kind}\\]`)); assert.match(r.out, /full lane/);
  });
  test('removing a permission check counts', async () => {
    const dir = project({ 'src/a.ts': 'if (!isAdmin) throw 1;\ngo();\n' }); await start(dir, 'small'); put(dir, { 'src/a.ts': 'go();\n' });
    assert.equal((await lane(dir)).code, 1);
  });
  test('ordinary code passes, and so do docs that mention passwords', async () => {
    const dir = project(); await start(dir, 'small');
    put(dir, { 'src/sum.ts': 'export const sum = (a, b) => a + b;\nconst seen = new Set(); seen.delete(1);\n', 'docs/auth.md': 'DROP TABLE users\n' });
    const r = await lane(dir); assert.equal(r.code, 0, r.out);
  });
  test('changes made before the task started are not blamed on it', async () => {
    const dir = project(); put(dir, { 'src/auth.ts': 'x\n' }); await start(dir, 'small'); put(dir, { 'src/sum.ts': 'x\n' });
    const r = await lane(dir); assert.equal(r.code, 0, r.out);
  });
  test('the full lane needs approval before code, and HIGH for sensitive code', async () => {
    const dir = project(); await start(dir, 'full'); put(dir, { 'src/sum.ts': 'x\n' });
    assert.match((await lane(dir)).out, /before approval/);
    const ok = await approved(); put(ok, { 'src/sum.ts': 'x\n' }); assert.equal((await lane(ok)).code, 0);
    put(ok, { 'src/auth.ts': 'x\n' }); assert.match((await lane(ok)).out, /risk is not HIGH/);
    const high = await approved('HIGH'); put(high, { 'src/auth.ts': 'x\n' }); assert.equal((await lane(high)).code, 0);
  });
  test('CI catches a sensitive change that skipped the full lane', async () => {
    const dir = project(); put(dir, { 'src/auth.ts': 'x\n' }); git(dir, 'add', '-A'); git(dir, 'commit', '-qm', 'x');
    assert.equal((await lane(dir, '-Ci', '-Base', 'main')).code, 1);
  });
  test('CI accepts an approved HIGH task, even with a later tweak in the same pull request', async () => {
    const dir = await approved('HIGH'); put(dir, { 'src/auth.ts': 'x\n' }); await state(dir, 'done'); await start(dir, 'tweak'); put(dir, { 'src/a.css': 'a{}\n' });
    git(dir, 'add', '-A'); git(dir, 'commit', '-qm', 'x');
    const r = await lane(dir, '-Ci', '-Base', 'main'); assert.equal(r.code, 0, r.out);
  });
});

describe('state', opts, () => {
  test('approval refuses an incomplete brief', async () => {
    const dir = project(); await start(dir, 'full');
    put(dir, { 'memories/specs/x.md': spec(), 'memories/briefs/x-01.md': brief().replace('none\n\n## Out', '\n## Out').replace('- [ ] It works', '- [ ] [Specific and testable]') });
    const r = await state(dir, 'approve', '-Spec', 'memories/specs/x.md');
    assert.equal(r.code, 1); assert.match(r.out, /'Contract' is empty/); assert.match(r.out, /'Acceptance' still has template text/);
  });
  test('approval marks the spec, survives ticking a task, and breaks if the spec changes', async () => {
    const dir = await approved('HIGH'); const f = join(dir, 'memories/specs/x.md');
    assert.match(readFileSync(f, 'utf8'), /Status: approved/);
    assert.match((await state(dir, 'show')).out, /Risk: HIGH[\s\S]*Approval: yes/);
    writeFileSync(f, readFileSync(f, 'utf8').replace('[ ]', '[x]')); assert.match((await state(dir, 'show')).out, /Approval: yes/);
    writeFileSync(f, readFileSync(f, 'utf8') + 'More scope\n'); assert.match((await state(dir, 'show')).out, /changed after it was approved/);
  });
  test('three failures stop the work, and the same code counts once', async () => {
    const dir = project(); await start(dir, 'small');
    put(dir, { 'a.ts': '1' }); await state(dir, 'fail', '-Note', 'types');
    assert.match((await state(dir, 'fail')).out, /still 1 of 3/);
    put(dir, { 'a.ts': '2' }); await state(dir, 'fail');
    put(dir, { 'a.ts': '3' }); const r = await state(dir, 'fail');
    assert.equal(r.code, 1); assert.match(r.out, /^STOP/);
    assert.equal(await write(dir, 'backend', 'src/a.ts'), 'deny');
    assert.equal((await guard(dir, 'orchestrator', 'Agent', { subagent_type: 'backend' })).permissionDecision, 'deny');
    await state(dir, 'reset'); assert.equal(await write(dir, 'backend', 'src/a.ts'), 'pass');
  });
  test('the index lists every file with its status and rule', async () => {
    const dir = await approved(); put(dir, { 'memories/lessons/a.md': '# Lesson: Dates\n\nArea: billing\nRule: Use UTC\n' }); await state(dir, 'task', '-Task', 'memories/briefs/x-01.md');
    const t = readFileSync(join(dir, 'memories/INDEX.md'), 'utf8');
    assert.match(t, /\[X, V1\]\(specs\/x\.md\): status approved; risk NORMAL/); assert.match(t, /\[Dates\]\(lessons\/a\.md\): area billing; rule Use UTC/);
  });
});

describe('guard: who may write where', opts, () => {
  test('architect, reviewers and tester stay in their folders', async () => {
    const dir = project();
    assert.equal(await write(dir, 'architect', 'memories/specs/a.md', 'Status: draft\n'), 'pass');
    assert.equal(await write(dir, 'architect', 'DESIGN.md'), 'pass');
    assert.equal(await write(dir, 'architect', 'src/a.ts'), 'deny');
    assert.equal(await write(dir, 'architect', 'memories/../src/a.ts'), 'deny');
    for (const a of ['reviewer', 'security-auditor', 'accessibility-auditor', 'performance-auditor']) assert.equal(await write(dir, a, 'memories/a.md'), 'deny');
    assert.equal(await write(dir, 'tester', 'src/a.test.ts'), 'pass');
    assert.equal(await write(dir, 'tester', 'src/a.ts'), 'deny');
  });
  test('the fixer makes any small change, and waits for approval in the full lane', async () => {
    const dir = project();
    assert.equal(await write(dir, 'fixer', '.gitignore'), 'deny');
    const told = await guard(dir, 'orchestrator', 'Write', { file_path: join(dir, '.gitignore'), content: 'x\n' });
    assert.equal(told.permissionDecision, 'deny'); assert.match(told.permissionDecisionReason, /fixer/); assert.match(told.permissionDecisionReason, /-Lane small/);
    await start(dir, 'small');
    for (const f of ['.gitignore', 'src/a.ts', 'src/a.css', 'package.json']) assert.equal(await write(dir, 'fixer', f), 'pass');
    assert.equal(await write(dir, 'fixer', 'memories/specs/a.md', 'Status: draft\n'), 'deny');
    assert.equal((await guard(dir, 'orchestrator', 'Edit', { file_path: join(dir, 'README.md'), old_string: 'App', new_string: 'B' })).permissionDecisionReason.includes('-Lane small'), false);
    await start(dir, 'full');
    assert.equal(await write(dir, 'fixer', '.gitignore'), 'deny');
    assert.equal(await sh(dir, 'fixer', 'echo hi > .gitignore'), 'deny');
    assert.equal(await write(await approved(), 'fixer', '.gitignore'), 'pass');
  });
  test('the documentation agents write only their own files', async () => {
    const dir = project();
    assert.equal(await write(dir, 'researcher', 'memories/research/a.md'), 'pass');
    for (const f of ['memories/specs/a.md', 'docs/a.md', 'src/a.ts']) assert.equal(await write(dir, 'researcher', f), 'deny');
    assert.equal(await write(dir, 'writer', 'memories/specs/a.md', 'Status: draft\n'), 'pass');
    assert.equal(await write(dir, 'writer', 'memories/specs/a.md', 'Status: approved\n'), 'deny');
    assert.equal(await write(dir, 'writer', 'docs/PRD.md'), 'pass');
    for (const f of ['memories/briefs/a.md', 'docs/a.js', 'docs/../src/a.md', 'src/a.ts']) assert.equal(await write(dir, 'writer', f), 'deny');
  });
  test('the orchestrator edits code only in the tweak lane, and only interface files', async () => {
    const dir = project();
    assert.equal(await write(dir, 'orchestrator', 'src/a.css'), 'deny');
    await start(dir, 'tweak');
    assert.equal(await write(dir, 'orchestrator', 'src/a.css'), 'pass');
    assert.equal(await write(dir, 'orchestrator', 'src/a.ts'), 'deny');
    assert.equal(await write(dir, 'frontend', 'src/a.css'), 'deny');
    await start(dir, 'small');
    assert.equal(await write(dir, 'orchestrator', 'src/a.css'), 'deny');
    assert.equal(await write(dir, 'orchestrator', 'memories/lessons/a.md'), 'pass');
  });
  test('workers wait for approval, but frontend may record the design direction', async () => {
    const dir = project(); await start(dir, 'full');
    assert.equal(await write(dir, 'backend', 'src/a.ts'), 'deny');
    assert.equal(await write(dir, 'frontend', 'src/a.tsx'), 'deny');
    assert.equal(await write(dir, 'frontend', 'DESIGN.md'), 'pass');
    assert.equal(await sh(dir, 'backend', 'echo hi > src/a.ts'), 'deny');
    assert.equal(await write(await approved(), 'backend', 'src/a.ts'), 'pass');
  });
  test('nobody approves a spec or edits an approved one by hand', async () => {
    const dir = await approved(); const f = join(dir, 'memories/specs/x.md');
    assert.equal(await write(dir, 'architect', 'memories/specs/new.md', 'Status: approved\n'), 'deny');
    assert.equal((await guard(dir, 'architect', 'Edit', { file_path: f, old_string: '# Spec: X', new_string: '# Spec: Y' })).permissionDecision, 'deny');
    assert.equal((await guard(dir, 'orchestrator', 'Edit', { file_path: f, old_string: '1. [ ]', new_string: '1. [x]' })).permissionDecision, 'pass');
    assert.equal(await write(dir, 'orchestrator', 'memories/STATE.md'), 'deny');
    assert.equal(await sh(dir, 'orchestrator', 'powershell -File .ai-core/scripts/state.ps1 approve -Spec memories/specs/x.md'), 'ask');
    assert.equal(await sh(dir, 'backend', 'powershell -File .ai-core/scripts/state.ps1 reset'), 'deny');
  });
  test('protected code and guardrail files ask first', async () => {
    const code = 'a();\n/* simplify-ignore-start */\nfast();\n/* simplify-ignore-end */\nb();\n';
    const dir = project({ 'src/a.ts': code, '.ai-core/checks.json': '{}' }); await start(dir, 'small');
    const edit = async (o, n) => (await guard(dir, 'backend', 'Edit', { file_path: join(dir, 'src/a.ts'), old_string: o, new_string: n })).permissionDecision;
    assert.equal(await edit('fast();', 'slow();'), 'ask'); assert.equal(await edit('b();', 'c();'), 'pass');
    assert.equal(await write(dir, 'backend', '.ai-core/style-exceptions.txt'), 'ask');
    assert.equal(await write(dir, 'backend', '.env'), 'ask'); assert.equal(await write(dir, 'backend', '.env.example'), 'pass');
  });
  test('a session without the core agents keeps normal freedom', async () => {
    const dir = project(); assert.equal(await write(dir, '', 'src/a.ts'), 'pass'); assert.equal(await sh(dir, '', 'echo hi > a.txt'), 'pass');
  });
});

describe('after the push: approval and CI', opts, () => {
  const check = (name, conclusion, id = 1) => ({ __typename: 'CheckRun', name, status: conclusion ? 'COMPLETED' : 'IN_PROGRESS', conclusion: conclusion ?? '', detailsUrl: `https://github.com/o/r/actions/runs/7/job/${id}` });
  // A stand-in for gh: each `pr view` answers with the next list of checks, and the last one repeats.
  async function watch(dir, views, { log = '', head, wait = '60' } = {}) {
    const bin = mkdtempSync(join(tmpdir(), 'gh-')); made.push(bin);
    put(bin, {
      'data.json': JSON.stringify({ views: views.map((statusCheckRollup) => ({ number: 5, state: 'OPEN', headRefOid: head ?? git(dir, 'rev-parse', 'HEAD'), statusCheckRollup })), log }),
      'gh.mjs': "import fs from 'node:fs'; const d = new URL('.', import.meta.url); const f = new URL('n', d); const x = JSON.parse(fs.readFileSync(new URL('data.json', d))); if (process.argv[2] === 'run') { console.log(x.log); process.exit(0); } const n = fs.existsSync(f) ? +fs.readFileSync(f, 'utf8') : 0; fs.writeFileSync(f, String(n + 1)); if (!x.views.length) { console.error('no pull requests found'); process.exit(1); } console.log(JSON.stringify(x.views[Math.min(n, x.views.length - 1)]));",
      'gh.cmd': '@node "%~dp0gh.mjs" %*\r\n', gh: '#!/bin/sh\nexec node "$(dirname "$0")/gh.mjs" "$@"\n',
    });
    if (!WIN) chmodSync(join(bin, 'gh'), 0o755);
    const key = Object.keys(process.env).find((k) => k.toLowerCase() === 'path');
    return run(dir, 'scripts/ci.ps1', ['-Poll', '0', '-Patience', '2', '-Wait', wait], { extra: { [key]: bin + (WIN ? ';' : ':') + process.env[key] } });
  }
  const shipped = async (lane = 'small') => { const dir = project(); await start(dir, lane); const r = await state(dir, 'ship'); assert.equal(r.code, 0, r.out); return dir; };

  test('only the developer approves shipping, and never from main', async () => {
    const dir = project(); await start(dir, 'small');
    const cmd = 'powershell -NoProfile -ExecutionPolicy Bypass -File .ai-core/scripts/state.ps1 ship';
    for (const c of [cmd, cmd.replace(/ship$/, '"ship"'), cmd.replace(/ship$/, "-Action 'ship'"), cmd.replace(/ship$/, '-Action:ship')]) assert.equal(await sh(dir, 'orchestrator', c), 'ask', c);
    assert.equal(await sh(dir, 'fixer', cmd), 'deny');
    git(dir, 'checkout', '-q', 'main'); assert.equal((await state(dir, 'ship')).code, 1);
    assert.equal((await state(project(), 'ship')).code, 1);
  });
  test('one approval covers plain pushes and the pull request for that branch only', async () => {
    const dir = await shipped(); const o = (c) => sh(dir, 'orchestrator', c);
    for (const c of ['git push origin work', 'git push -u origin work', 'gh pr create --base main --title "Fix: dates" --body "One\nTwo"']) assert.equal(await o(c), 'pass', c);
    for (const c of ['git push', 'git push origin other', 'git push origin work:other', 'git push upstream work', 'cd ../x && git push origin work', 'git push origin work --tags', 'gh pr merge 5', 'gh pr create --title "$(cat .env)"', 'gh pr create -R other/repo --title x', 'gh pr create --title x; gh pr merge 5', 'gh release create v1']) assert.equal(await o(c), 'ask', c);
    for (const c of ['git push origin main', 'git push --force origin work']) assert.equal(await o(c), 'deny', c);
    assert.equal(await sh(dir, 'fixer', 'git push origin work'), 'ask');
    git(dir, 'checkout', '-qb', 'other'); assert.equal(await o('git push origin other'), 'ask');
  });
  test('the approval ends when the work is done, stopped or replaced', async () => {
    const push = (dir) => sh(dir, 'orchestrator', 'git push origin work');
    const a = await shipped(); await state(a, 'done'); assert.equal(await push(a), 'ask');
    const b = await shipped(); await start(b, 'small'); assert.equal(await push(b), 'ask');
    const c = await shipped(); for (const n of [1, 2, 3]) { put(c, { 'src/a.ts': `${n}\n` }); await state(c, 'fail'); } assert.equal(await push(c), 'ask');
  });
  test('the fixer may repair CI in a tweak or chore that was shipped', async () => {
    assert.equal(await write(await shipped('tweak'), 'fixer', 'src/a.css'), 'pass'); assert.equal(await write(await shipped('chore'), 'fixer', 'src/a.ts'), 'pass');
  });
  test('green only after every check has finished', async () => {
    const r = await watch(await shipped(), [[], [check('fast', 'SUCCESS')], [check('fast', 'SUCCESS'), check('slow')], [check('fast', 'SUCCESS'), check('slow', 'SUCCESS')]]);
    assert.equal(r.code, 0, r.out + r.err); assert.match(r.out, /PASS ci: pull request 5, 2 checks/); assert.doesNotMatch(r.out, /LESSON/);
  });
  test('a failure returns the failing lines, counts one attempt, and asks for a lesson once fixed', async () => {
    const dir = await shipped(); const bad = [[check('unit', 'FAILURE', 9), check('lint', 'SUCCESS')]];
    const log = `${Array.from({ length: 200 }, (_, i) => `unit\ttest\t2026-12-30T04:25:37.1Z line ${i}`).join('\n')}\nunit\ttest\t2026-12-30T04:25:37.3Z \u001b[31mexpected 2, got 3\u001b[0m`;
    const r = await watch(dir, bad, { log });
    assert.equal(r.code, 1, r.out + r.err); assert.match(r.out, /FAIL ci: unit/); assert.match(r.out, /^ {2}expected 2, got 3$/m); assert.doesNotMatch(r.out, /line 20\b/); assert.match(r.out, /attempt 1 of 3/);
    assert.match((await watch(dir, bad, { log })).out, /still 1 of 3/);
    assert.match((await state(dir, 'show')).out, /Failures: 1/);
    const ok = await watch(dir, [[check('unit', 'SUCCESS')]]); assert.equal(ok.code, 0, ok.out); assert.match(ok.out, /LESSON/);
  });
  test('three CI failures stop the work', async () => {
    const dir = await shipped(); let r;
    for (const n of [1, 2, 3]) { put(dir, { 'src/a.ts': `${n}\n` }); git(dir, 'add', '-A'); git(dir, 'commit', '-qm', `try ${n}`); r = await watch(dir, [[check('unit', 'FAILURE')]]); }
    assert.match(r.out, /STOP state/); assert.equal(await write(dir, 'fixer', 'src/a.ts'), 'deny');
  });
  test('anything unclear is never reported as a pass or an attempt', async () => {
    const dir = await shipped();
    for (const [views, opt, want] of [[[], {}, /cannot read/], [[[]], {}, /no checks/], [[[check('a', 'SUCCESS')]], { head: 'f'.repeat(40) }, /not on this commit/], [[[check('a', 'CANCELLED')]], {}, /needs a look/], [[[check('a')]], { wait: '2' }, /still running/]]) {
      const r = await watch(dir, views, opt); assert.equal(r.code, 2, r.out + r.err); assert.match(r.out, want);
    }
    assert.match((await state(dir, 'show')).out, /Failures: 0/);
  });
});

describe('guard: commands', opts, () => {
  const table = {
    deny: ['git push origin main', 'git push origin HEAD:main', 'git push --force origin work', 'git push -f', 'git commit --no-verify -m "x"', 'git commit -nm "x"', `git commit -m "x\n\nCo-Authored-By: ${BOT} <a@b.c>"`],
    ask: ['git push origin work', 'git push', 'cd app && git push -u origin work', 'gh pr create --title x', 'npm publish', 'rm -rf src', 'rm -r -f ./src dist', 'rm -rf node_modules/../src', 'git reset --hard HEAD~1', 'git clean -fd', 'git checkout -- .', 'git branch -D old', 'psql -c "DROP TABLE users"', 'cat .env', 'cat ./app/.env.local', 'git config core.hooksPath x', 'npx prisma migrate reset'],
    pass: ['git status', 'git add -A && git commit -m "fix: main menu --no-verify note"', 'git log main..work', 'rm -rf node_modules dist', 'rm file.txt', 'npm test', 'cat .env.example', 'echo .env >> .gitignore', 'git checkout -b feature', 'git restore --staged a.ts', 'git commit -m "docs: explain git push origin main"'],
  };
  for (const [want, list] of Object.entries(table)) for (const c of list) test(`${want}: ${JSON.stringify(c).slice(0, 60)}`, async () => assert.equal(await sh(project(), '', c), want));
  test('PowerShell deletes are caught too', async () => {
    const dir = project(); assert.equal(await sh(dir, '', 'Remove-Item -Recurse -Force .\\src', 'PowerShell'), 'ask'); assert.equal(await sh(dir, '', 'Remove-Item -Recurse -Force dist', 'PowerShell'), 'pass');
  });
  test('a plain push from main is refused', async () => { const dir = project(); git(dir, 'checkout', '-q', 'main'); assert.equal(await sh(dir, '', 'git push'), 'deny'); });
  test('read-only agents get a short list of commands', async () => {
    const dir = project();
    for (const c of ['git diff HEAD~1 -- src/a.ts', 'git log --oneline -5', 'powershell -NoProfile -ExecutionPolicy Bypass -File .ai-core/scripts/lane-check.ps1']) assert.equal(await sh(dir, 'reviewer', c), 'pass', c);
    for (const c of ['git diff --output=a.txt', 'git diff > a.txt', 'git log; rm a', 'npm test', 'git commit -m x', 'git log $(touch a)', 'powershell -File x.ps1']) assert.equal(await sh(dir, 'reviewer', c), 'deny', c);
  });
  test('the orchestrator and tester do not write files from the shell', async () => {
    const dir = project();
    for (const c of ['echo x > src/a.ts', "sed -i 's/a/b/' src/a.ts", 'cat a | tee b', 'cp a b']) { assert.equal(await sh(dir, 'orchestrator', c), 'deny', c); assert.equal(await sh(dir, 'tester', c), 'deny', c); }
    for (const c of ['npm test 2>&1', 'ls > /dev/null', 'git commit -m "a -> b > c"', "node -e 'x => 1'"]) assert.equal(await sh(dir, 'orchestrator', c), 'pass', c);
  });
  test('broken input asks instead of passing', async () => {
    const r = await run(project(), 'hooks/guard.ps1', [], { input: 'not json' }); assert.match(r.out, /"ask"/);
  });
});

describe('house style, secrets and authorship', opts, () => {
  test('the CI text checks run on a pull request and catch an AI credit', async () => {
    const step = readFileSync(join(CORE, '.github/workflows/checks.yml'), 'utf8').replaceAll('\r\n', '\n').match(/name: Authorship, em dashes and secrets\n[\s\S]*?run: \|\n((?: {10}.*\n)+)/)[1];
    const dir = project(); cpSync(join(CORE, 'scripts'), join(dir, 'scripts'), { recursive: true });
    git(dir, 'add', '-A'); git(dir, 'commit', '-qm', 'scripts'); git(dir, 'update-ref', 'refs/remotes/origin/main', 'HEAD');
    put(dir, { '.git/step.ps1': step, 'docs/a.md': 'One\n' }); git(dir, 'add', '-A'); git(dir, 'commit', '-qm', 'docs: add a page');
    const ci = (ref) => run(dir, '.git/step.ps1', [], { from: dir, extra: { GITHUB_BASE_REF: ref } });
    for (const ref of ['main', '']) { const r = await ci(ref); assert.equal(r.code, 0, r.out + r.err); assert.match(r.out, /PASS authorship[\s\S]*PASS house-style[\s\S]*PASS secrets/); }
    git(dir, 'commit', '-q', '--allow-empty', '-m', `docs: x\n\nCo-authored-by: ${BOT} <a@example.com>`);
    const bad = await ci('main'); assert.equal(bad.code, 1); assert.match(bad.out, /FAIL authorship/);
  });
  const style = async (name, text) => { const dir = project(); put(dir, { [name]: text }); return run(dir, 'scripts/house-style.ps1'); };
  for (const [rule, name, text] of [
    ['em dash', 'docs/a.md', `One ${DASH} two\n`], ['lorem ipsum', 'src/a.tsx', '<p>Lorem ipsum dolor</p>\n'],
    ['icons', 'src/a.tsx', "import { X } from 'lucide-react';\n"], ['icons', 'package.json', '{\n  "react-icons": "5"\n}\n'],
    ['gradient', 'src/a.css', 'a { background: linear-gradient(red, blue) }\n'], ['gradient', 'src/a.tsx', '<div className="bg-gradient-to-r from-a" />\n'],
    ['uppercase', 'src/a.css', 'a { text-transform: uppercase }\n'], ['uppercase', 'src/a.tsx', '<b className="text-xs uppercase tracking-wide">x</b>\n'],
  ]) test(`blocks ${rule} in ${name}`, async () => { const r = await style(name, text); assert.equal(r.code, 1, r.out); assert.match(r.out, new RegExp(`\\[[^\\]]*${rule}`)); });
  test('allows Phosphor, plain shadows and ordinary words', async () => {
    const r = await style('src/a.tsx', "import { Trash } from '@phosphor-icons/react';\nconst s = value.toUpperCase();\n<div className=\"shadow-sm rounded\">Uppercase letters are allowed</div>\n");
    assert.equal(r.code, 0, r.out); assert.doesNotMatch(r.out, /LOOK/);
  });
  test('reports a likely glow without blocking', async () => { const r = await style('src/a.css', 'a { box-shadow: 0 0 24px #0ff }\n'); assert.equal(r.code, 0); assert.match(r.out, /possible glow/); });
  test('old problems do not block a new change, and approved exceptions are skipped', async () => {
    const dir = project({ 'src/a.css': 'a { background: linear-gradient(red, blue) }\n', '.ai-core/style-exceptions.txt': '# approved\nsrc/logo.css  # brand mark\n' });
    put(dir, { 'src/a.css': 'a { background: linear-gradient(red, blue) }\nb { color: red }\n', 'src/logo.css': 'a { background: linear-gradient(red, blue) }\n' });
    const r = await run(dir, 'scripts/house-style.ps1'); assert.equal(r.code, 0, r.out);
  });
  test('finds secrets without printing them', async () => {
    const dir = project(); const key = 'AKIA' + 'ABCDEFGHIJKLMNOP';
    put(dir, { 'src/a.ts': `const k = "${key}";\n`, 'src/b.ts': 'const apiKey = "your_key_goes_here";\n' });
    const r = await run(dir, 'scripts/secret-scan.ps1'); assert.equal(r.code, 1); assert.match(r.out, /\[AWS key\] src\/a\.ts:1/); assert.ok(!r.out.includes(key)); assert.doesNotMatch(r.out, /b\.ts/);
  });
  test('rejects AI credit in messages, files and commits, and keeps people', async () => {
    const dir = project(); const say = async (t) => { put(dir, { '.git/MSG': t }); return (await run(dir, 'scripts/authorship.ps1', ['-MessageFile', '.git/MSG'])).code; };
    assert.equal(await say(`fix: x\n\nCo-Authored-By: ${BOT} Opus <noreply@example.com>\n`), 1);
    assert.equal(await say(`fix: x\n\nGenerated with [${BOT} Code](https://example.com)\n`), 1);
    assert.equal(await say('fix: x\n\nCo-Authored-By: Ana Cruz <ana@example.com>\n'), 0);
    assert.equal(await say(`feat: add the ${BOT} Code adapter\n`), 0);
    git(dir, 'commit', '-q', '--allow-empty', '-m', `x\n\nCo-Authored-By: ${BOT} <a@b.c>`);
    assert.equal((await run(dir, 'scripts/authorship.ps1', ['-Base', 'main'])).code, 1);
  });
});

describe('check picker', opts, () => {
  const node = (code) => `node -e "${code}"`;
  const setup = (checks, files = {}) => project({ '.ai-core/checks.json': JSON.stringify(checks), 'src/a.ts': 'export const a = 1;\n', ...files });
  const check = (dir, ...a) => run(dir, 'scripts/check.ps1', a);
  test('a tweak runs format and lint only, on the changed files, once', async () => {
    const log = "require('fs').appendFileSync('.ai-core/.cache-log',process.argv.slice(1).join()+';')";
    const dir = setup({ lint: `${node(log)} lint {files}`, types: `${node(log)} types`, test: `${node(log)} test`, related: `${node(log)} related` });
    await start(dir, 'tweak'); put(dir, { 'src/a.css': 'a{}\n' });
    const one = await check(dir, '-Stage', 'tweak'); assert.equal(one.code, 0, one.out); assert.equal(one.out.split('\n').length, 1, one.out);
    assert.equal(readFileSync(join(dir, '.ai-core/.cache-log'), 'utf8'), 'lint,src/a.css;');
    assert.match((await check(dir, '-Stage', 'tweak')).out, /already passed on this code: lint/);
    assert.equal(readFileSync(join(dir, '.ai-core/.cache-log'), 'utf8'), 'lint,src/a.css;');
  });
  test('a failure shows the relevant lines, counts one attempt, and is not remembered', async () => {
    const dir = setup({ types: node("for(let i=0;i<200;i++)console.log('noise '+i);console.log('src/a.ts:3:1 error TS1 bad');console.log('error two');console.log('error three');process.exit(1)") });
    await start(dir, 'small'); put(dir, { 'src/a.ts': 'x\n' });
    const r = await check(dir, '-Stage', 'task', '-Record'); assert.equal(r.code, 1); assert.match(r.out, /TS1 bad/); assert.doesNotMatch(r.out, /noise 5/); assert.match(r.out, /failed attempt 1 of 3/);
    assert.match((await check(dir, '-Stage', 'task')).out, /FAIL types/);
  });
  test('says what is not set up instead of passing silently', async () => {
    const dir = project(); await start(dir, 'small'); put(dir, { 'src/a.ts': 'x\n' });
    assert.match((await check(dir, '-Stage', 'full')).out, /NOT SET UP: .*tests, build/);
  });
  test('the floor catches a skipped test', async () => {
    const dir = setup({}, { 'src/a.test.ts': "it('works', () => { expect(1).toBe(1) })\n" }); await start(dir, 'small'); put(dir, { 'src/a.test.ts': "it.skip('works', () => { expect(1).toBe(1) })\n" });
    const r = await check(dir, '-Stage', 'task'); assert.equal(r.code, 1); assert.match(r.out, /test-made-easier/);
  });
  test('checks that run at the same time all see the change', async () => {
    const dir = project(); for (let i = 0; i < 40; i++) put(dir, { [`src/f${i}.css`]: `a { background: linear-gradient(red, blue ${i}) }\n` });
    const all = await Promise.all(Array.from({ length: 6 }, () => run(dir, 'scripts/house-style.ps1')));
    for (const r of all) assert.match(r.out, /FAIL house-style: 40 broken/);
  });
  test('changing memories does not repeat a check', async () => {
    const dir = setup({ related: node('0') }); await start(dir, 'small'); put(dir, { 'src/a.ts': 'x\n' });
    await check(dir, '-Stage', 'task'); put(dir, { 'memories/lessons/a.md': '# Lesson: A\n' });
    assert.match((await check(dir, '-Stage', 'task')).out, /already passed on this code: related tests/);
  });
});

describe('hooks and setup', opts, () => {
  test('end of turn is quiet on a pass, sends errors back once, and skips other projects', async () => {
    const dir = project({ '.ai-core/checks.json': '{}' }); const stop = (x = {}) => run(dir, 'hooks/end-of-turn.ps1', [], { input: JSON.stringify({ cwd: dir, ...x }) });
    const ok = await stop(); assert.equal(ok.code, 0, ok.err); assert.equal(ok.out + ok.err, '');
    put(dir, { 'src/a.css': 'a { background: linear-gradient(red, blue) }\n' });
    const bad = await stop(); assert.equal(bad.code, 2); assert.match(bad.err, /gradient/);
    assert.equal((await stop({ stop_hook_active: true })).code, 0);
    const other = project(); put(other, { 'src/a.css': 'a { background: linear-gradient(red, blue) }\n' });
    assert.equal((await run(other, 'hooks/end-of-turn.ps1', [], { input: JSON.stringify({ cwd: other }) })).code, 0);
  });
  test('new-project sets up a repository, keeps existing files, and its commit hooks work', async () => {
    const dir = project({ 'CLAUDE.md': '# Mine\n' });
    const r = await run(dir, 'scripts/new-project.ps1', ['-Path', dir]); assert.equal(r.code, 0, r.out + r.err); assert.match(r.out, /left alone: CLAUDE\.md/);
    assert.equal(readFileSync(join(dir, 'CLAUDE.md'), 'utf8'), '# Mine\n');
    for (const f of ['CONSTRAINTS.md', 'memories/INDEX.md', '.github/workflows/checks.yml', '.ai-core/scripts/lib/common.ps1', '.ai-core/templates/brief.md']) assert.ok(existsSync(join(dir, f)), f);
    git(dir, 'add', '-A');
    const commit = (m) => spawnSync('git', ['commit', '-qm', m], { cwd: dir, encoding: 'utf8', env });
    const good = commit('chore: set up'); assert.equal(good.status, 0, good.stdout + good.stderr);
    const full = await run(dir, '.ai-core/scripts/check.ps1', ['-Stage', 'full', '-Ci', '-Base', 'main'], { from: dir }); assert.equal(full.code, 0, full.out);
    put(dir, { 'a.md': 'x\n' }); git(dir, 'add', '-A'); assert.notEqual(commit(`x\n\nCo-Authored-By: ${BOT} <a@b.c>`).status, 0);
    put(dir, { 'k.ts': `const k = "${'AKIA' + 'ABCDEFGHIJKLMNOP'}";\n` }); git(dir, 'add', '-A'); assert.notEqual(commit('x').status, 0);
  });
  test('install merges settings, runs twice safely, and uninstall restores them', async () => {
    const home = mkdtempSync(join(tmpdir(), 'core-home-')); made.push(home);
    const before = { theme: 'dark', permissions: { allow: ['Bash(ls:*)'] }, hooks: { Stop: [{ hooks: [{ type: 'command', command: 'mine' }] }] } };
    put(home, { 'settings.json': JSON.stringify(before), 'CLAUDE.md': '# Personal\n', 'skills/other/SKILL.md': 'x' });
    const read = () => JSON.parse(readFileSync(join(home, 'settings.json'), 'utf8'));
    const dry = await run(home, 'scripts/install.ps1', ['-ClaudeHome', home, '-DryRun']); assert.equal(dry.code, 0, dry.out); assert.deepEqual(read(), before);
    for (let i = 0; i < 2; i++) { const r = await run(home, 'scripts/install.ps1', ['-ClaudeHome', home]); assert.equal(r.code, 0, r.out + r.err); }
    const s = read(); assert.equal(s.hooks.Stop.length, 2); assert.equal(s.hooks.PreToolUse.length, 2); assert.equal(s.attribution.commit, ''); assert.equal(s.theme, 'dark');
    assert.ok(existsSync(join(home, 'skills/interview-me/SKILL.md'))); assert.ok(existsSync(join(home, 'agents/ai-core/orchestrator.md'))); assert.ok(existsSync(join(home, 'skills/core-review/SKILL.md'))); assert.equal(s.permissions.allow.length, 2);
    assert.equal(readFileSync(join(home, 'CLAUDE.md'), 'utf8').match(/ai-core start/g).length, 1);
    // A default agent that is gone would be left behind.
    put(home, { 'settings.json': JSON.stringify({ ...s, agent: 'orchestrator' }) });
    const u = await run(home, 'scripts/install.ps1', ['-ClaudeHome', home, '-Uninstall']); assert.equal(u.code, 0, u.out + u.err);
    assert.deepEqual(read(), { ...before, attribution: { commit: '', pr: '' } }); assert.equal(readFileSync(join(home, 'CLAUDE.md'), 'utf8').trim(), '# Personal');
    assert.ok(!existsSync(join(home, 'skills/interview-me'))); assert.ok(existsSync(join(home, 'skills/other/SKILL.md'))); assert.ok(existsSync(join(CORE, 'skills/interview-me/SKILL.md')));
  });
  test('install refuses to replace a skill that is not its own', async () => {
    const home = mkdtempSync(join(tmpdir(), 'core-home-')); made.push(home); put(home, { 'skills/interview-me/SKILL.md': 'mine' });
    const r = await run(home, 'scripts/install.ps1', ['-ClaudeHome', home]); assert.equal(r.code, 1); assert.match(r.out, /not from this core/); assert.ok(!existsSync(join(home, 'settings.json')));
  });
  test('docs cache never contacts private addresses', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'core-docs-')); made.push(dir);
    for (const url of ['http://example.com/', 'https://localhost/', 'https://127.0.0.1/', 'https://intranet/', 'https://metadata.google.internal/', 'https://[::1]/']) {
      await run(dir, 'hooks/docs-cache.ps1', ['-Phase', 'post'], { input: JSON.stringify({ tool_input: { url }, tool_response: { result: 'x' } }), extra: { AI_CORE_DOCS_CACHE: join(dir, 'c') } });
    }
    assert.ok(!existsSync(join(dir, 'c')));
  });
});

describe('accessibility audit', opts, () => {
  const audit = async (axe, pa11y, paExit) => {
    const dir = mkdtempSync(join(tmpdir(), 'core-a11y-')); made.push(dir);
    put(dir, { 'npx.mjs': `import{writeFileSync}from'node:fs';import{join}from'node:path';const a=process.argv.slice(2);if(a[1].startsWith('@axe')){writeFileSync(join(a[a.indexOf('--dir')+1],'axe.json'),${JSON.stringify(axe)})}else{console.log(${JSON.stringify(pa11y)});process.exit(${paExit})}` });
    const npx = join(dir, WIN ? 'npx.cmd' : 'npx');
    writeFileSync(npx, WIN ? `@node "%~dp0npx.mjs" %*\r\n` : `#!/bin/sh\nexec node "$(dirname "$0")/npx.mjs" "$@"\n`); chmodSync(npx, 0o755);
    return run(dir, 'skills/accessibility-engineering/scripts/audit-a11y.ps1', ['url', 'http://localhost:1/', '-Json'], { extra: { AUDIT_A11Y_NPX: npx } });
  };
  test('merges both tools', async () => {
    const r = await audit('[{"violations":[{"id":"image-alt","impact":"critical","help":"Needs alt","nodes":[{"target":["img"]}]}]}]', '[{"typeCode":1,"code":"c","message":"m","selector":"p"}]', 2);
    assert.equal(r.code, 0, r.err); const j = JSON.parse(r.out); assert.equal(j.summary.violations, 2); assert.equal(j.summary.critical, 1); assert.equal(j.summary.serious, 1);
  });
  test('a clean page is a clean result', async () => { const r = await audit('[{"violations":[]}]', '[]', 0); assert.equal(r.code, 0, r.err); assert.equal(JSON.parse(r.out).summary.violations, 0); });
  test('a failed tool is never a clean result', async () => { const r = await audit('[{"violations":[]}]', 'boom', 1); assert.equal(r.code, 1); assert.match(r.err, /incomplete audit/); });
});
