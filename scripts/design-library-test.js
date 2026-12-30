'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { spawnSync } = require('child_process');

const SKILL = path.join(__dirname, '..', 'skills', 'frontend-ui-engineering');
const run = (...args) => spawnSync(process.execPath, [path.join(SKILL, 'scripts', 'library.mjs'), ...args], { encoding: 'utf8' });
const TABLES = ['styles', 'colors', 'fonts', 'logo-styles', 'logo-colors', 'logo-industries', 'slide-layouts', 'slide-strategies', 'slide-copy'];

test('every table can be searched and quoted cells are read whole', () => {
  const queries = { styles: 'minimal dashboard', colors: 'healthcare', fonts: 'professional saas', 'logo-styles': 'wordmark', 'logo-colors': 'trust finance', 'logo-industries': 'healthcare', 'slide-layouts': 'problem', 'slide-strategies': 'investor pitch', 'slide-copy': 'problem agitation' };
  for (const table of TABLES) {
    const r = run(table, queries[table]);
    assert.equal(r.status, 0, `${table}: ${r.stderr}`);
    assert.ok(r.stdout.startsWith('## ') && r.stdout.split('\n## ').length <= 3, `${table} returns one to three rows`);
  }
  assert.match(run('fonts', 'modern professional poppins', '1').stdout, /^## Modern Professional\n[\s\S]*Heading Font: Poppins\n[\s\S]*Body Font: Open Sans\n/);
});
test('a wrong table or an empty result says so', () => {
  assert.equal(run('nope', 'x').status, 2);
  assert.equal(run('styles').status, 2);
  assert.equal(run('styles', 'minimal', 'many').status, 2);
  const none = run('styles', 'zzzzqqq'); assert.equal(none.status, 1); assert.match(none.stdout, /No match/);
});
test('the library never suggests what the house style forbids', () => {
  assert.deepEqual(fs.readdirSync(path.join(SKILL, 'data')).sort(), TABLES.map((t) => `${t}.csv`).sort());
  for (const t of TABLES) {
    const text = fs.readFileSync(path.join(SKILL, 'data', `${t}.csv`), 'utf8');
    assert.ok(!text.includes(String.fromCharCode(0x2014)), `${t} has an em dash`);
    const hit = text.match(/.*(gradient|glow|neon\b|glassmorph|aurora|vaporwave|uppercase|all.caps|emoji|lorem).*/i);
    assert.equal(hit, null, `${t}: ${hit && hit[0].slice(0, 160)}`);
  }
});
