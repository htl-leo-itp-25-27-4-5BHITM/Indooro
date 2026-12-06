#!/usr/bin/env node
// Checker for docs/engineering/research/positioning-technologies-comparison.md
// (change compare-positioning-technologies-study). Node built-ins only.
// Usage: node scripts/docs/check-technology-study.mjs <file> [--root <dir>]
// Exit 0 clean, 1 findings, 2 usage or unreadable file.

import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

export const BANNER = "Status: literature study. No measurements, no purchase, no decision.";

export const SECTIONS = [
  "1. Question and scope",
  "2. Evidence rules",
  "3. Candidates",
  "4. Criteria",
  "5. Comparison matrix",
  "6. Relation to AD-2 and the decision rule",
  "7. Gaps and what would close them",
  "8. References",
];

const TAG_RE = /\[(?:R\d+(?:, R\d+)*|source needed)\]/;
const TAG_END_RE = /\[(?:R\d+(?:, R\d+)*|source needed)\]\s*$/;
const REF_USE_RE = /\[(R\d+(?:, R\d+)*)\]/g;
const FIGURE_RE = /(?<![\w.])\d+(?:[.,]\d+)?\s?(?:m2|cm|dBm|dB|GHz|MHz|Hz|ms|m|s|%)(?![\w])/;
const MEASUREMENT_RE = /\b(we measured|our measurements?|measured by the team|our field tests?)\b/i;
const CURRENCY_RE = /[€$£]\s?\d|\d\s?(?:EUR|USD|GBP|CHF|euros?|dollars?)\b|\b(?:EUR|USD|GBP|CHF)\s?\d/i;
const PURCHASE_RE =
  /\b(?:buy|buys|buying|purchase|purchases|purchasing|order|orders|ordering|procure|procures|procuring)\s+(?:[\w-]+\s+){0,2}(?:anchors?|tags?|beacons?|modules?|devices?|hardware)\b/i;

function stripCode(s) {
  return s.replace(/`[^`]*`/g, "");
}

function splitRow(line) {
  let t = line.trim();
  if (!t.startsWith("|")) return null;
  t = t.replace(/^\|/, "").replace(/\|$/, "");
  return t.split("|").map((c) => c.trim());
}

function isSeparator(cells) {
  return cells.every((c) => /^:?-{2,}:?$/.test(c));
}

export function checkStudy(text, { repoRoot = process.cwd() } = {}) {
  const findings = [];
  const add = (line, code, detail = "") => findings.push({ line, code, detail });
  const lines = text.split(/\r?\n/);

  // Banner: second non-empty line.
  const nonEmpty = [];
  for (let i = 0; i < lines.length && nonEmpty.length < 2; i++) {
    if (lines[i].trim() !== "") nonEmpty.push(i);
  }
  if (nonEmpty.length < 2 || lines[nonEmpty[1]].trim() !== BANNER) {
    add(nonEmpty.length < 2 ? 1 : nonEmpty[1] + 1, "MISSING_BANNER", BANNER);
  }
  const bannerIdx = nonEmpty.length >= 2 ? nonEmpty[1] : -1;

  // Sections, in order.
  const headingAt = new Map(); // title -> index
  const found = [];
  lines.forEach((l, i) => {
    const m = /^##\s+(.*?)\s*$/.exec(l);
    if (m) {
      found.push({ title: m[1], i });
      if (!headingAt.has(m[1])) headingAt.set(m[1], i);
    }
  });
  let lastIdx = -1;
  for (const title of SECTIONS) {
    const idx = headingAt.get(title);
    if (idx === undefined || idx < lastIdx) {
      add(1, "MISSING_SECTION", title);
    } else {
      lastIdx = idx;
    }
  }
  // Section index per line (0 = before section 1, 1..8 otherwise).
  const sectionOf = new Array(lines.length).fill(0);
  {
    let cur = 0;
    for (let i = 0; i < lines.length; i++) {
      const m = /^##\s+(.*?)\s*$/.exec(lines[i]);
      if (m) {
        const k = SECTIONS.indexOf(m[1]);
        cur = k >= 0 ? k + 1 : cur;
      }
      sectionOf[i] = cur;
    }
  }

  // Comparison matrix (section 5).
  let headerSeen = false;
  for (let i = 0; i < lines.length; i++) {
    if (sectionOf[i] !== 5) continue;
    const cells = splitRow(lines[i]);
    if (!cells) continue;
    if (isSeparator(cells)) continue;
    if (!headerSeen) {
      headerSeen = true;
      if (cells.length !== 5) add(i + 1, "MATRIX_SHAPE", `expected criterion column and 4 candidate columns, got ${cells.length}`);
      continue;
    }
    for (let c = 1; c < cells.length; c++) {
      if (!TAG_END_RE.test(cells[c])) add(i + 1, "UNTAGGED_CELL", cells[c]);
    }
    if (cells.length !== 5) add(i + 1, "MATRIX_SHAPE", `row has ${cells.length} cells`);
  }
  if (!headerSeen && headingAt.has(SECTIONS[4])) add(headingAt.get(SECTIONS[4]) + 1, "MATRIX_SHAPE", "no matrix table");

  // References (section 8).
  const defs = new Map(); // id -> first line
  for (let i = 0; i < lines.length; i++) {
    if (sectionOf[i] !== 8) continue;
    const cells = splitRow(lines[i]);
    if (!cells || isSeparator(cells)) continue;
    const m = /^R(\d+)$/.exec(cells[0] ?? "");
    if (!m) continue;
    const id = `R${m[1]}`;
    if (defs.has(id)) add(i + 1, "DUPLICATE_REF", id);
    else defs.set(id, i + 1);
    const paths = [...(cells[2] ?? "").matchAll(/`([^`]+)`/g)].map((m) => m[1].split(/[\s#]/)[0]);
    if (paths.length === 0) {
      add(i + 1, "REF_FILE_MISSING", `${id}: no backticked path in "Found in"`);
    }
    for (const p of paths) {
      if (!fs.existsSync(path.join(repoRoot, p))) add(i + 1, "REF_FILE_MISSING", p);
    }
  }
  const used = new Set();
  for (let i = 0; i < lines.length; i++) {
    if (sectionOf[i] === 8) continue;
    for (const m of lines[i].matchAll(REF_USE_RE)) {
      for (const id of m[1].split(", ")) {
        used.add(id);
        if (!defs.has(id)) add(i + 1, "UNKNOWN_REF", id);
      }
    }
  }
  for (const [id, line] of defs) if (!used.has(id)) add(line, "UNUSED_REF", id);

  // Per-line rules.
  for (let i = 0; i < lines.length; i++) {
    if (i === bannerIdx) continue;
    const raw = lines[i];
    const l = stripCode(raw);
    const sec = sectionOf[i];
    if (sec !== 2 && sec !== 8 && !/^#/.test(raw)) {
      // Table rows are checked cell by cell, other lines as a whole.
      const units = sec === 5 && splitRow(l) ? splitRow(l) : [l];
      for (const u of units) {
        if (FIGURE_RE.test(u) && !TAG_RE.test(u)) add(i + 1, "UNTAGGED_FIGURE", u.trim().slice(0, 80));
      }
    }
    if (MEASUREMENT_RE.test(l)) add(i + 1, "MEASUREMENT_CLAIM", MEASUREMENT_RE.exec(l)[0]);
    if (CURRENCY_RE.test(l) || PURCHASE_RE.test(l)) {
      add(i + 1, "PURCHASE_OR_PRICE", (CURRENCY_RE.exec(l) ?? PURCHASE_RE.exec(l))[0]);
    }
  }

  // Anchors to the decision documents.
  if (!text.includes("AD-2") || !text.includes("POSITIONING_DECISION.md")) {
    add(1, "MISSING_ANCHOR_REFERENCE", "AD-2 and POSITIONING_DECISION.md must both be named");
  }

  findings.sort((a, b) => a.line - b.line || a.code.localeCompare(b.code) || a.detail.localeCompare(b.detail));
  return findings;
}

function findRepoRoot(startDir) {
  let dir = path.resolve(startDir);
  for (;;) {
    if (fs.existsSync(path.join(dir, ".git"))) return dir;
    const up = path.dirname(dir);
    if (up === dir) return null;
    dir = up;
  }
}

function main(argv) {
  const args = argv.slice(2);
  let file = null;
  let root = null;
  for (let i = 0; i < args.length; i++) {
    if (args[i] === "--root") root = args[++i];
    else if (file === null) file = args[i];
  }
  if (!file || (args.includes("--root") && !root)) {
    process.stderr.write("usage: check-technology-study.mjs <file> [--root <dir>]\n");
    return 2;
  }
  let text;
  try {
    text = fs.readFileSync(file, "utf8");
  } catch (e) {
    process.stderr.write(`cannot read ${file}: ${e.message}\n`);
    return 2;
  }
  const repoRoot = root ?? findRepoRoot(path.dirname(path.resolve(file))) ?? process.cwd();
  const findings = checkStudy(text, { repoRoot });
  for (const f of findings) process.stdout.write(`${file}:${f.line}: ${f.code}${f.detail ? " " + f.detail : ""}\n`);
  return findings.length ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  process.exit(main(process.argv));
}
