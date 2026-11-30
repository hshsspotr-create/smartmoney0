#!/usr/bin/env node
// فحص قائمة المنع على ملفات قفل npm (TL-03، Q1 في docs/qa/2026-11-30-foundation.md).
// يقرأ أنماط npm من docs/security/package-denylist.txt بالقواعد نفسها التي يطبّقها app/tool على pub:
//   - السطر: `<ecosystem> <regex>   # تعليق`. والتعليق يبدأ بـ # في أول السطر أو بعد مسافة.
//   - ecosystem واحد من pub | maven | cocoapods | npm، والسطر جزءان بالضبط، والتعبير صالح.
//     أي سطر خاطئ يُفشل الفحص (رمز الخروج 2) حتى لا تُتجاهل قاعدة بصمت.
//   - المطابقة على الاسم كاملاً (^(?:regex)$) دون حساسية لحالة الأحرف.
// ويطبّقها على كل package-lock.json وnpm-shrinkwrap.json ملتزم (أو الملفات الممرّرة وسيطاً):
//   - كل مفاتيح `packages` (lockfileVersion 2 و3)، ومنها المتداخلة node_modules/a/node_modules/b، والنطاقات @scope/x.
//   - الحقل `name` في المدخل (الأسماء المستعارة npm:real@x) ومفتاح المدخل كلاهما.
//   - تبعيات الجذر المعلنة (dependencies وdevDependencies وoptionalDependencies وpeerDependencies).
//   - شجرة `dependencies` في lockfileVersion 1 إن وُجدت.
// دون تبعيات: Node.js 18 فما فوق فقط.
//
// الاستخدام: node scripts/security/check-npm-denylist.mjs [--denylist <path>] [lockfile ...]
// رموز الخروج: 0 سليم، 1 مخالفة، 2 خطأ في القائمة أو في ملف قفل.

import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const ECOSYSTEMS = new Set(['pub', 'maven', 'cocoapods', 'npm']);

function fail(code, msg) {
  process.stderr.write(`${msg}\n`);
  process.exit(code);
}

export function parseDenylist(text) {
  const rules = [];
  const lines = text.split('\n');
  for (let i = 0; i < lines.length; i++) {
    let line = lines[i];
    const m = line.match(/\s#|^#/);
    if (m) line = line.slice(0, m.index);
    line = line.trim();
    if (!line) continue;
    const parts = line.split(/\s+/);
    if (parts.length !== 2 || !ECOSYSTEMS.has(parts[0])) {
      throw new Error(`package-denylist.txt:${i + 1} invalid format: ${line}`);
    }
    let pattern;
    try {
      pattern = new RegExp(`^(?:${parts[1]})$`, 'i');
    } catch (e) {
      throw new Error(`package-denylist.txt:${i + 1} invalid regex: ${parts[1]} (${e.message})`);
    }
    rules.push({ ecosystem: parts[0], source: parts[1], line: i + 1, pattern });
  }
  return rules;
}

// كل الأسماء في ملف قفل، مع مكان ظهور كل منها (للرسالة).
export function lockfileNames(json) {
  const names = new Map(); // name -> where
  const add = (name, where) => {
    if (typeof name === 'string' && name && !names.has(name)) names.set(name, where);
  };
  const pkgs = json.packages;
  if (pkgs && typeof pkgs === 'object') {
    for (const [key, entry] of Object.entries(pkgs)) {
      const idx = key.lastIndexOf('node_modules/');
      if (idx >= 0) add(key.slice(idx + 'node_modules/'.length), `packages["${key}"]`);
      if (entry && typeof entry === 'object') {
        if (key !== '' ) add(entry.name, `packages["${key}"].name`);
        for (const field of ['dependencies', 'devDependencies', 'optionalDependencies', 'peerDependencies']) {
          const deps = entry[field];
          if (deps && typeof deps === 'object') {
            for (const dep of Object.keys(deps)) add(dep, `packages["${key}"].${field}`);
          }
        }
      }
    }
  }
  // lockfileVersion 1: شجرة dependencies متداخلة.
  const walk = (deps, path) => {
    if (!deps || typeof deps !== 'object') return;
    for (const [name, entry] of Object.entries(deps)) {
      add(name, `${path}.${name}`);
      if (entry && typeof entry === 'object') {
        if (entry.requires && typeof entry.requires === 'object') {
          for (const req of Object.keys(entry.requires)) add(req, `${path}.${name}.requires`);
        }
        walk(entry.dependencies, `${path}.${name}.dependencies`);
      }
    }
  };
  walk(json.dependencies, 'dependencies');
  return names;
}

export function check(rules, files, read = (f) => readFileSync(f, 'utf8')) {
  const npmRules = rules.filter((r) => r.ecosystem === 'npm');
  const violations = [];
  for (const file of files) {
    let json;
    try {
      json = JSON.parse(read(file));
    } catch (e) {
      throw new Error(`${file}: cannot parse lockfile (${e.message})`);
    }
    for (const [name, where] of lockfileNames(json)) {
      const rule = npmRules.find((r) => r.pattern.test(name));
      if (rule) violations.push({ file, name, where, rule });
    }
  }
  return violations;
}

function trackedLockfiles() {
  const out = execFileSync(
    'git',
    ['-c', 'core.quotePath=false', 'ls-files', '-z', '--', '*package-lock.json', '*npm-shrinkwrap.json'],
    { cwd: repoRoot, encoding: 'utf8' },
  );
  return out.split('\0').filter(Boolean).map((f) => resolve(repoRoot, f));
}

function main(argv) {
  let denylist = resolve(repoRoot, 'docs/security/package-denylist.txt');
  const files = [];
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--denylist') denylist = resolve(argv[++i] ?? fail(2, '--denylist needs a path'));
    else files.push(resolve(argv[i]));
  }
  let rules;
  try {
    rules = parseDenylist(readFileSync(denylist, 'utf8'));
  } catch (e) {
    fail(2, `ERROR: ${e.message}`);
  }
  if (!rules.some((r) => r.ecosystem === 'npm')) fail(2, 'ERROR: no npm rules in the denylist');
  const targets = files.length ? files : trackedLockfiles();
  if (!targets.length) fail(2, 'ERROR: no package-lock.json found');
  let violations;
  try {
    violations = check(rules, targets);
  } catch (e) {
    fail(2, `ERROR: ${e.message}`);
  }
  if (violations.length) {
    process.stderr.write('ERROR: denied npm packages (docs/security/package-denylist.txt, ADR-000 section 6):\n');
    for (const v of violations) {
      process.stderr.write(
        `  ${v.name}  in ${v.file.replace(repoRoot + '/', '')} ${v.where}  (rule line ${v.rule.line}: npm ${v.rule.source})\n`,
      );
    }
    process.exit(1);
  }
  const rel = targets.map((f) => f.replace(repoRoot + '/', '')).join(', ');
  process.stdout.write(`npm denylist check: OK (${rules.filter((r) => r.ecosystem === 'npm').length} rules, ${rel})\n`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2));
}
