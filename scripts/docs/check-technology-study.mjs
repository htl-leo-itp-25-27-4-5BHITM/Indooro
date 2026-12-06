#!/usr/bin/env node
// Checker for docs/engineering/research/positioning-technologies-comparison.md (EP-63).
// Built-in modules only. Output is sorted by line and code, so identical input gives identical output.
import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

export const BANNER = 'Status: literature study. No measurements, no purchase, no decision.';

export const SECTIONS = [
  '1. Question and scope',
  '2. Evidence rules',
  '3. Candidates',
  '4. Criteria',
  '5. Comparison matrix',
  '6. Relation to AD-2 and the decision rule',
  '7. Gaps and what would close them',
  '8. References',
];

const TAG_END = /\[(?:R\d+(?:, R\d+)*|source needed)\]\s*$/;
const TAG_ANY = /\[(?:R\d+(?:, R\d+)*|source needed)\]/;
const REF_USE = /\[(R\d+(?:, R\d+)*)\]/g;
const UNIT = '(?:m2|cm|dBm|dB|GHz|MHz|Hz|ms|m|s|%)';
const FIGURE = new RegExp(`(?<![\\w.])\\d+(?:[.,]\\d+)?\\s?${UNIT}(?![A-Za-z0-9])`);
const MEASUREMENT = /\b(we measured|our measurements?|measured by the team|our field tests?)\b/i;
const CURRENCY = /(?:[€$]\s?\d|\d\s?[€$]|\b\d+(?:[.,]\d+)?\s?(?:EUR|USD)\b|\b(?:EUR|USD)\s?\d)/i;
const PURCHASE = /\b(?:buy|purchase|order|procure)(?:s|d|ing)?\b(?:\s+\w+){0,3}?\s+(?:anchors?|tags?|beacons?|modules?|devices?)\b/i;

function stripCode(line) {
  return line.replace(/`[^`]*`/g, '');
}

function cells(line) {
  const t = line.trim().replace(/^\|/, '').replace(/\|$/, '');
  return t.split('|').map((c) => c.trim());
}

function isSeparator(line) {
  return /^\s*\|[\s:|-]+\|\s*$/.test(line);
}

export function checkStudy(text, { repoRoot } = {}) {
  const findings = [];
  const add = (line, code, detail = '') => findings.push({ line, code, detail });
  const lines = text.split(/\r?\n/);

  // banner: second non-empty line
  const nonEmpty = [];
  lines.forEach((l, i) => { if (l.trim() !== '') nonEmpty.push([i + 1, l.trim()]); });
  if (nonEmpty.length < 2 || nonEmpty[1][1] !== BANNER) add(nonEmpty[1] ? nonEmpty[1][0] : 1, 'MISSING_BANNER', BANNER);

  // sections
  const heads = [];
  lines.forEach((l, i) => {
    const m = /^##\s+(.+?)\s*$/.exec(l);
    if (m) heads.push({ line: i + 1, title: m[1] });
  });
  let cursor = -1;
  for (const title of SECTIONS) {
    const idx = heads.findIndex((h, k) => k > cursor && h.title === title);
    if (idx === -1) add(1, 'MISSING_SECTION', title);
    else cursor = idx;
  }
  const sectionOf = new Array(lines.length + 1).fill(0);
  let current = 0;
  for (let n = 1; n <= lines.length; n++) {
    const h = heads.find((x) => x.line === n);
    if (h) { const m = /^(\d+)\./.exec(h.title); current = m ? Number(m[1]) : 0; }
    sectionOf[n] = current;
  }

  // matrix cells
  lines.forEach((l, i) => {
    const n = i + 1;
    if (sectionOf[n] !== 5 || !l.trim().startsWith('|') || isSeparator(l)) return;
    // skip the header row: the first table row after the heading
    let k = i - 1;
    while (k >= 0 && lines[k].trim() === '') k--;
    const prevIsTable = k >= 0 && lines[k].trim().startsWith('|');
    if (!prevIsTable) return;
    const c = cells(l);
    for (let j = 1; j < Math.max(c.length, 5); j++) {
      if (c[j] === undefined || !TAG_END.test(c[j])) add(n, 'UNTAGGED_CELL', `column ${j + 1}`);
    }
  });

  // references
  const defined = new Map();
  lines.forEach((l, i) => {
    const n = i + 1;
    if (sectionOf[n] !== 8 || !l.trim().startsWith('|') || isSeparator(l)) return;
    const c = cells(l);
    const m = /^R(\d+)$/.exec(c[0] || '');
    if (!m) return;
    const id = `R${m[1]}`;
    if (defined.has(id)) add(n, 'DUPLICATE_REF', id);
    else defined.set(id, n);
    const p = /`([^`]+)`/.exec(c[2] || '');
    if (p && repoRoot) {
      const rel = p[1].split('#')[0].split(' ')[0];
      if (!fs.existsSync(path.join(repoRoot, rel))) add(n, 'REF_FILE_MISSING', rel);
    } else if (!p) {
      add(n, 'REF_FILE_MISSING', '(no backticked path)');
    }
  });
  const used = new Set();
  lines.forEach((l, i) => {
    const n = i + 1;
    if (sectionOf[n] === 8) return;
    for (const m of stripCode(l).matchAll(REF_USE)) {
      for (const id of m[1].split(', ')) {
        used.add(id);
        if (!defined.has(id)) add(n, 'UNKNOWN_REF', id);
      }
    }
  });
  for (const [id, n] of defined) if (!used.has(id)) add(n, 'UNUSED_REF', id);

  // figures, claims, prices
  lines.forEach((l, i) => {
    const n = i + 1;
    const s = stripCode(l);
    const sec = sectionOf[n];
    if (sec !== 0 && sec !== 2 && sec !== 8 && !isSeparator(l) && l.trim() !== BANNER) {
      if (FIGURE.test(s) && !TAG_ANY.test(s)) add(n, 'UNTAGGED_FIGURE', FIGURE.exec(s)[0]);
    }
    const mm = MEASUREMENT.exec(s);
    if (mm) add(n, 'MEASUREMENT_CLAIM', mm[0]);
    const pr = CURRENCY.exec(s) || PURCHASE.exec(s);
    if (pr) add(n, 'PURCHASE_OR_PRICE', pr[0]);
  });

  if (!text.includes('AD-2') || !text.includes('POSITIONING_DECISION.md')) {
    add(1, 'MISSING_ANCHOR_REFERENCE', 'AD-2 and POSITIONING_DECISION.md');
  }

  findings.sort((a, b) => a.line - b.line || (a.code < b.code ? -1 : a.code > b.code ? 1 : 0) || (a.detail < b.detail ? -1 : a.detail > b.detail ? 1 : 0));
  return findings;
}

function findRepoRoot(from) {
  let dir = path.dirname(path.resolve(from));
  for (;;) {
    if (fs.existsSync(path.join(dir, '.git'))) return dir;
    const up = path.dirname(dir);
    if (up === dir) return path.dirname(path.resolve(from));
    dir = up;
  }
}

export function main(argv) {
  const args = argv.slice();
  let root = null;
  const ri = args.indexOf('--root');
  if (ri !== -1) { root = args[ri + 1]; args.splice(ri, 2); }
  const file = args[0];
  if (!file) {
    process.stderr.write('usage: check-technology-study.mjs <study.md> [--root <repo dir>]\n');
    return 2;
  }
  let text;
  try { text = fs.readFileSync(file, 'utf8'); } catch (e) {
    process.stderr.write(`cannot read ${file}: ${e.code || e.message}\n`);
    return 2;
  }
  const findings = checkStudy(text, { repoRoot: root ? path.resolve(root) : findRepoRoot(file) });
  for (const f of findings) process.stdout.write(`${file}:${f.line}: ${f.code}${f.detail ? ' ' + f.detail : ''}\n`);
  return findings.length ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exitCode = main(process.argv.slice(2));
}
