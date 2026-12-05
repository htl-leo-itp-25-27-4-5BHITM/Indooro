#!/usr/bin/env node
// Checks that living documents name only repository paths that exist.
// Built-in modules only, no network. Configuration: scripts/docs/doc-reference-check.json.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const SKIP_DIRS = new Set(['.git', 'node_modules', 'target']);
const FORBIDDEN = /[*?<>{}$|… \t]/;

function globToRegex(glob) {
  let re = '';
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i];
    if (c === '*') {
      if (glob[i + 1] === '*') {
        if (glob[i + 2] === '/') { re += '(?:.*/)?'; i += 2; } else { re += '.*'; i += 1; }
      } else re += '[^/]*';
    } else if (c === '?') re += '[^/]';
    else re += c.replace(/[.+^${}()|[\]\\?]/g, '\\$&');
  }
  return new RegExp(`^${re}$`);
}

function walk(root, rel = '') {
  const out = [];
  for (const e of fs.readdirSync(path.join(root, rel), { withFileTypes: true })) {
    if (SKIP_DIRS.has(e.name)) continue;
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) out.push(...walk(root, r));
    else if (e.isFile()) out.push(r);
  }
  return out;
}

function validateConfig(config) {
  if (!config || typeof config !== 'object') return 'configuration is not an object';
  for (const key of ['include', 'exclude', 'allow']) {
    if (!Array.isArray(config[key])) return `missing or invalid key "${key}"`;
  }
  if (!config.include.every((g) => typeof g === 'string' && g)) return 'include entries must be non-empty strings';
  for (const e of config.exclude) {
    if (!e || typeof e.glob !== 'string' || !e.glob) return 'exclude entry without glob';
    if (typeof e.reason !== 'string' || !e.reason.trim()) return `exclude entry "${e.glob}" has no reason`;
  }
  for (const e of config.allow) {
    if (!e || typeof e.doc !== 'string' || typeof e.token !== 'string' || !e.doc || !e.token) return 'allow entry needs doc and token';
    if (typeof e.reason !== 'string' || !e.reason.trim()) return `allow entry "${e.doc} ${e.token}" has no reason`;
  }
  return null;
}

function exists(abs) {
  try { fs.statSync(abs); return true; } catch { return false; }
}

export function checkRepo(rootDir, config) {
  const configError = validateConfig(config);
  if (configError) return { findings: [], configError };

  const all = walk(rootDir).sort();
  const includeRes = config.include.map(globToRegex);
  const excludeRes = config.exclude.map((e) => globToRegex(e.glob));
  for (let i = 0; i < includeRes.length; i++) {
    if (!all.some((f) => includeRes[i].test(f))) {
      return { findings: [], configError: `include glob "${config.include[i]}" matches no file` };
    }
  }
  const docs = all.filter((f) => includeRes.some((r) => r.test(f)) && !excludeRes.some((r) => r.test(f)));
  const topDirs = new Set(fs.readdirSync(rootDir, { withFileTypes: true }).filter((e) => e.isDirectory() && !SKIP_DIRS.has(e.name)).map((e) => e.name));
  const used = new Set();
  const findings = [];

  const resolves = (doc, token) => {
    const bases = [rootDir];
    let dir = path.posix.dirname(doc);
    while (dir && dir !== '.') { bases.push(path.join(rootDir, dir)); dir = path.posix.dirname(dir); }
    return bases.some((b) => exists(path.join(b, token)));
  };

  for (const doc of docs) {
    const lines = fs.readFileSync(path.join(rootDir, doc), 'utf8').split(/\r?\n/);
    let fence = null;
    lines.forEach((text, idx) => {
      const lineNo = idx + 1;
      const m = /^\s*(```+|~~~+)/.exec(text);
      if (m) {
        if (!fence) fence = m[1][0]; else if (m[1][0] === fence) fence = null;
        return;
      }
      if (fence) return;
      for (const t of text.matchAll(/`([^`]+)`/g)) {
        let token = t[1].trim();
        token = token.replace(/::[A-Za-z0-9_.]+$/, '').replace(/:\d+(?:-\d+)?$/, '');
        if (!token.includes('/') || FORBIDDEN.test(token)) continue;
        if (!topDirs.has(token.split('/')[0])) continue;
        const allowIdx = config.allow.findIndex((a) => a.doc === doc && a.token === token);
        if (allowIdx >= 0) { used.add(allowIdx); continue; }
        if (!resolves(doc, token)) findings.push({ doc, line: lineNo, kind: 'MISSING_PATH', token });
      }
      for (const l of text.matchAll(/\[[^\]]*\]\(([^)\s]+)(?:\s+"[^"]*")?\)/g)) {
        const target = l[1];
        if (/^(https?:|mailto:|#)/i.test(target)) continue;
        const file = target.split('#')[0];
        if (!file) continue;
        let decoded = file;
        try { decoded = decodeURIComponent(file); } catch { /* keep raw */ }
        if (!exists(path.join(rootDir, path.posix.dirname(doc), decoded))) {
          findings.push({ doc, line: lineNo, kind: 'BROKEN_LINK', token: target.split('#')[0] });
        }
      }
    });
  }

  findings.sort((a, b) => (a.doc < b.doc ? -1 : a.doc > b.doc ? 1 : a.line - b.line || (a.token < b.token ? -1 : a.token > b.token ? 1 : 0)));
  const out = findings.map((f) => ({ ...f, text: `${f.doc}:${f.line}: ${f.kind} ${f.token}` }));
  const stale = config.allow
    .map((a, i) => ({ a, i }))
    .filter(({ i }) => !used.has(i))
    .map(({ a }) => ({ doc: a.doc, line: 0, kind: 'STALE_ALLOW', token: a.token, text: `STALE_ALLOW ${a.doc} ${a.token}` }))
    .sort((x, y) => (x.text < y.text ? -1 : 1));
  return { findings: [...out, ...stale], configError: null };
}

function findRepoRoot(start) {
  let dir = start;
  while (!fs.existsSync(path.join(dir, '.git'))) {
    const parent = path.dirname(dir);
    if (parent === dir) throw new Error('repository root (.git) not found');
    dir = parent;
  }
  return dir;
}

function main() {
  const root = findRepoRoot(path.dirname(fileURLToPath(import.meta.url)));
  let config;
  try {
    config = JSON.parse(fs.readFileSync(path.join(root, 'scripts/docs/doc-reference-check.json'), 'utf8'));
  } catch (e) {
    console.error(`CONFIG_ERROR ${e.message}`);
    process.exit(2);
  }
  const { findings, configError } = checkRepo(root, config);
  if (configError) { console.error(`CONFIG_ERROR ${configError}`); process.exit(2); }
  for (const f of findings) console.log(f.text);
  process.exit(findings.length ? 1 : 0);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
