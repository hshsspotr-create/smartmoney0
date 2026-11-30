#!/usr/bin/env node
// اختبار انحدار لـ check-npm-denylist.mjs (Q1). دون تبعيات.
// الاستخدام: node scripts/security/test-npm-denylist.mjs   (رمز الخروج 0 = كل الحالات نجحت)
import { mkdtempSync, writeFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { parseDenylist, check } from './check-npm-denylist.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const script = join(here, 'check-npm-denylist.mjs');
const realDenylist = resolve(here, '..', '..', 'docs/security/package-denylist.txt');
let pass = 0;
let fail = 0;
const ok = (cond, label) => {
  if (cond) pass++;
  else {
    fail++;
    console.log(`FAIL: ${label}`);
  }
};

const rules = parseDenylist((await import('node:fs')).readFileSync(realDenylist, 'utf8'));
const lock = (packages, extra = {}) => JSON.stringify({ name: 'x', lockfileVersion: 3, packages: { '': { name: 'x' }, ...packages }, ...extra });
const hits = (text) => check(rules, ['mem'], () => text).map((v) => v.name);

// --- يجب منعه
const denied = [
  ['top-level @sentry/node', lock({ 'node_modules/@sentry/node': { version: '9.0.0' } }), '@sentry/node'],
  ['nested under a plain package', lock({ 'node_modules/fastify': {}, 'node_modules/fastify/node_modules/@sentry/node': {} }), '@sentry/node'],
  ['nested scope under scope', lock({ 'node_modules/@a/b/node_modules/@datadog/browser-rum': {} }), '@datadog/browser-rum'],
  ['deeply nested', lock({ 'node_modules/a/node_modules/b/node_modules/dd-trace': {} }), 'dd-trace'],
  ['case-insensitive', lock({ 'node_modules/NewRelic': {} }), 'NewRelic'],
  ['@bugsnag scope', lock({ 'node_modules/@bugsnag/js': {} }), '@bugsnag/js'],
  ['@amplitude scope', lock({ 'node_modules/@amplitude/analytics-node': {} }), '@amplitude/analytics-node'],
  ['mixpanel prefix rule', lock({ 'node_modules/mixpanel-browser': {} }), 'mixpanel-browser'],
  ['pino transport to external service', lock({ 'node_modules/pino-datadog-transport': {} }), 'pino-datadog-transport'],
  ['alias: entry name differs from key', lock({ 'node_modules/logger': { name: 'dd-trace', version: '5.0.0' } }), 'dd-trace'],
  ['declared root dependency only', JSON.stringify({ lockfileVersion: 3, packages: { '': { name: 'x', dependencies: { 'posthog-node': '^4' } } } }), 'posthog-node'],
  ['declared root devDependency', JSON.stringify({ lockfileVersion: 3, packages: { '': { devDependencies: { '@segment/analytics-node': '^2' } } } }), '@segment/analytics-node'],
  ['lockfileVersion 1 nested tree', JSON.stringify({ lockfileVersion: 1, dependencies: { a: { version: '1', dependencies: { 'analytics-node': { version: '6' } } } } }), 'analytics-node'],
  ['lockfileVersion 1 requires', JSON.stringify({ lockfileVersion: 1, dependencies: { a: { version: '1', requires: { 'posthog-node': '^4' } } } }), 'posthog-node'],
];
for (const [label, text, name] of denied) ok(hits(text).includes(name), `denied: ${label} (${name}) -> ${JSON.stringify(hits(text))}`);

// --- يجب قبوله (الحزم المعتمدة وأسماء قريبة لا تطابق الاسم كاملاً)
const allowed = ['fastify', 'pino', 'pino-pretty', 'pino-abstract-transport', 'pg', 'pg-boss', 'node-pg-migrate',
  '@aws-sdk/client-kms', '@fastify/ajv-compiler', 'newrelic-not-really', 'my-dd-trace', '@sentry-internal/x', 'yaml', 'typescript-eslint'];
for (const name of allowed) ok(hits(lock({ [`node_modules/${name}`]: {} })).length === 0, `allowed: ${name}`);
ok(hits(JSON.stringify({ lockfileVersion: 3, packages: {} })).length === 0, 'empty lockfile');

// --- صيغة القائمة: كل سطر خاطئ يُرفض
const bad = [
  ['three parts', 'npm foo bar'],
  ['unknown ecosystem', 'pip requests'],
  ['missing regex', 'npm'],
  ['invalid regex', 'npm foo(['],
];
for (const [label, text] of bad) {
  let threw = false;
  try { parseDenylist(text); } catch { threw = true; }
  ok(threw, `format rejected: ${label}`);
}
ok(parseDenylist('# c\n\nnpm  foo   # trailing comment\n').length === 1, 'comments and blank lines ignored');
ok(parseDenylist('npm a#b').length === 1 && parseDenylist('npm a#b')[0].source === 'a#b', '# without preceding space is part of the regex');

// --- طرف لطرف (CLI)
const dir = mkdtempSync(join(tmpdir(), 'npm-denylist-'));
try {
  const run = (...args) => spawnSync(process.execPath, [script, ...args], { encoding: 'utf8' });
  const badLock = join(dir, 'package-lock.json');
  writeFileSync(badLock, lock({ 'node_modules/fastify': {}, 'node_modules/@sentry/node': {} }));
  let r = run(badLock);
  ok(r.status === 1 && r.stderr.includes('@sentry/node') && /rule line \d+: npm @sentry\/\.\*/.test(r.stderr), `CLI violation exit 1 with rule line (got ${r.status}: ${r.stderr.trim()})`);
  const goodLock = join(dir, 'good.json');
  writeFileSync(goodLock, lock({ 'node_modules/fastify': {} }));
  r = run(goodLock);
  ok(r.status === 0, `CLI clean exit 0 (got ${r.status})`);
  const badList = join(dir, 'deny.txt');
  writeFileSync(badList, 'npm @sentry/.*\nnpm too many parts\n');
  r = run('--denylist', badList, goodLock);
  ok(r.status === 2 && r.stderr.includes(':2 invalid format'), `CLI bad denylist exit 2 (got ${r.status}: ${r.stderr.trim()})`);
  const notJson = join(dir, 'broken.json');
  writeFileSync(notJson, '{not json');
  r = run(notJson);
  ok(r.status === 2, `CLI unparsable lockfile exit 2 (got ${r.status})`);
  r = run();
  ok(r.status === 0 && r.stdout.includes('backend/package-lock.json'), `CLI default: committed lockfiles clean (got ${r.status}: ${r.stdout.trim()} ${r.stderr.trim()})`);
} finally {
  rmSync(dir, { recursive: true, force: true });
}

console.log(`test-npm-denylist: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
