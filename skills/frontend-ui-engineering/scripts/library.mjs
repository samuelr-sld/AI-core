#!/usr/bin/env node
// Finds the best rows in one design table, so nobody has to load the whole table.
//   node library.mjs <table> "<words>" [how many, default 3]
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const DATA = new URL('../data/', import.meta.url);
const tables = readdirSync(DATA).map((f) => f.replace('.csv', ''));
const [table, query, count = '3'] = process.argv.slice(2);
if (!tables.includes(table) || !query || !/^[1-9]\d*$/.test(count)) {
  console.error(`Use: node ${fileURLToPath(import.meta.url)} <table> "<words>" [how many]\nTables: ${tables.join(', ')}`);
  process.exit(2);
}

function parse(text) {
  const rows = [[]];
  for (const [, quoted, plain, end] of text.matchAll(/(?:"((?:[^"]|"")*)"|([^,\n]*))(,|\n|$)/g)) {
    rows.at(-1).push(quoted === undefined ? plain : quoted.replaceAll('""', '"'));
    if (end === '\n') rows.push([]);
    if (end === '') break;
  }
  return rows.filter((r) => r.length > 1);
}
const words = (text) => new Set(text.toLowerCase().match(/[a-z0-9]{2,}/g) ?? []);

const [head, ...rows] = parse(readFileSync(new URL(`${table}.csv`, DATA), 'utf8').replaceAll('\r\n', '\n'));
const found = rows.map((row) => ({ row, name: words(row[0]), all: words(row.join(' ')) }));
// A rare word says more than a common one, and a match in the name counts double.
for (const word of words(query)) {
  const hits = found.filter((f) => f.all.has(word));
  for (const f of hits) f.score = (f.score ?? 0) + Math.log(1 + rows.length / hits.length) * (f.name.has(word) ? 2 : 1);
}
const best = found.filter((f) => f.score).sort((a, b) => b.score - a.score).slice(0, Number(count));
if (!best.length) { console.log(`No match in ${table}. Try broader words.`); process.exit(1); }
console.log(best.map(({ row }) => `## ${row[0]}\n${head.slice(1).map((h, i) => `${h}: ${row[i + 1]}`).filter((l) => !l.endsWith(': ')).join('\n')}`).join('\n\n'));
