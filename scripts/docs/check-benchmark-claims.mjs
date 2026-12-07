#!/usr/bin/env node
// Checker for hand-written benchmark documents (change scan-benchmark-docs-for-production-claims).
// Fails when an included document names a number with a latency, throughput or capacity unit ("40 ms",
// "500 req/s", "500 concurrent users") in a paragraph without the word synthetic/simulated, when a required
// disclaimer word is missing, or when an allow-list entry matches nothing. A lexical tripwire, not a proof.
// Node built-ins only.
// Usage: node scripts/docs/check-benchmark-claims.mjs [--root <dir>] [--config <file>]
// Exit 0 clean, 1 findings, 2 usage or configuration error.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_ROOT = path.join(HERE, "..", "..");
const DEFAULT_CONFIG = path.join(HERE, "benchmark-claims-check.json");

const UNIT =
  "ms|msecs?|[µμ]s|us|ns|milliseconds?|microseconds?|nanoseconds?|s|secs?|seconds?|minutes?|mins?|" +
  "req/s(?:ec)?|requests?/s(?:ec)?|\\w+ per (?:second|minute)|qps|rps|ops/s|users?|concurrent\\s+\\w+|visitors?";
const QUANTITY_RE = () => new RegExp(`(?<![\\w.\\-/])\\d[\\d.,]*\\s?(?:${UNIT})(?![\\w])`, "giu");
const MIN_REASON = 20;
const CONFIG_KEYS = new Set(["include", "labels", "allow"]);

// Same idea as globToRegex in check-doc-references.mjs (copied: the helper is not exported there).
function globToRegex(glob) {
  let re = "^";
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i];
    if (c === "*") {
      if (glob[i + 1] === "*") {
        if (glob[i + 2] === "/") { re += "(?:.*/)?"; i += 2; } else { re += ".*"; i += 1; }
      } else re += "[^/]*";
    } else if (c === "?") re += "[^/]";
    else re += c.replace(/[.+^${}()|[\]\\]/g, "\\$&");
  }
  return new RegExp(`${re}$`);
}

const blank = (s) => s.replace(/[^\n]/g, " ");

// Blanks fenced code, inline code, link targets and URLs with spaces of equal length (line numbers stay).
function mask(text) {
  const out = [];
  let fence = null;
  for (const raw of text.split(/\r?\n/)) {
    const m = /^\s*(`{3,}|~{3,})/.exec(raw);
    if (fence) {
      if (m && m[1][0] === fence[0] && m[1].length >= fence.length) fence = null;
      out.push(" ".repeat(raw.length));
    } else if (m) {
      fence = m[1];
      out.push(" ".repeat(raw.length));
    } else {
      out.push(
        raw
          .replace(/`[^`]*`/g, blank)
          .replace(/\]\([^)]*\)/g, (s) => "]" + " ".repeat(s.length - 1))
          .replace(/\b[a-z][a-z0-9+.-]*:\/\/\S+/gi, blank),
      );
    }
  }
  return out;
}

// Findings: { line, code, detail }. `used` (Set of allow entry indexes) collects entries that suppressed a match.
export function checkDocument(text, config, docPath = "", include = null, used = new Set()) {
  const findings = [];
  const raw = text.split(/\r?\n/);
  const masked = mask(text);
  const labels = (config.labels ?? []).map((l) => l.toLowerCase());
  const allow = config.allow ?? [];

  // paragraphs: blank-line separated blocks; a heading line is its own block
  const paragraphs = [];
  let cur = null;
  masked.forEach((l, i) => {
    if (!l.trim()) { cur = null; return; }
    const heading = /^\s*#{1,6}\s/.test(raw[i]);
    if (heading || !cur) { cur = []; paragraphs.push(cur); }
    cur.push(i);
    if (heading) cur = null;
  });

  for (const p of paragraphs) {
    const joined = p.map((i) => masked[i]).join("\n").toLowerCase();
    if (labels.some((l) => joined.includes(l))) continue;
    for (const i of p) {
      for (const m of masked[i].matchAll(QUANTITY_RE())) {
        const idx = allow.findIndex((a) => a.doc === docPath && raw[i].includes(a.text));
        if (idx >= 0) { used.add(idx); continue; }
        findings.push({ line: i + 1, code: "UNLABELLED_QUANTITY", detail: `"${m[0]}"` });
      }
    }
  }
  const lower = text.toLowerCase();
  for (const word of include?.requireMention ?? []) {
    if (!lower.includes(word.toLowerCase())) findings.push({ line: 0, code: "MISSING_MENTION", detail: word });
  }
  return findings;
}

function validateConfig(cfg) {
  if (!cfg || typeof cfg !== "object" || Array.isArray(cfg)) return "configuration is not an object";
  for (const k of Object.keys(cfg)) if (!CONFIG_KEYS.has(k)) return `unknown configuration key "${k}"`;
  if (!Array.isArray(cfg.include) || !cfg.include.length) return "include must be a non-empty array";
  for (const e of cfg.include) {
    if (!e || typeof e.glob !== "string" || !e.glob) return "include entry without glob";
    if (e.requireMention !== undefined && !Array.isArray(e.requireMention)) return `include "${e.glob}": requireMention must be an array`;
  }
  if (!Array.isArray(cfg.labels) || !cfg.labels.length) return "labels must be a non-empty array";
  for (const a of cfg.allow ?? []) {
    if (!a || typeof a.doc !== "string" || typeof a.text !== "string" || !a.doc || !a.text) return "allow entry needs doc and text";
    if (typeof a.reason !== "string" || a.reason.trim().length < MIN_REASON) {
      return `allow entry "${a.text}" needs a reason of at least ${MIN_REASON} characters`;
    }
  }
  return null;
}

function listFiles(root, dir = "") {
  const out = [];
  for (const e of fs.readdirSync(path.join(root, dir), { withFileTypes: true })) {
    if (e.name === ".git" || e.name === "node_modules" || e.name === "target") continue;
    const rel = dir ? `${dir}/${e.name}` : e.name;
    if (e.isDirectory()) out.push(...listFiles(root, rel));
    else out.push(rel);
  }
  return out;
}

function main(argv) {
  const args = argv.slice(2);
  let root = DEFAULT_ROOT;
  let configFile = DEFAULT_CONFIG;
  for (let i = 0; i < args.length; i++) {
    if ((args[i] === "--root" || args[i] === "--config") && args[i + 1] !== undefined) {
      if (args[i] === "--root") root = args[++i];
      else configFile = args[++i];
    } else {
      process.stderr.write("usage: check-benchmark-claims.mjs [--root <dir>] [--config <file>]\n");
      return 2;
    }
  }
  let cfg;
  try {
    cfg = JSON.parse(fs.readFileSync(configFile, "utf8"));
  } catch (e) {
    process.stderr.write(`cannot read configuration: ${e.message}\n`);
    return 2;
  }
  const bad = validateConfig(cfg);
  if (bad) {
    process.stderr.write(`configuration error: ${bad}\n`);
    return 2;
  }
  let all;
  try {
    all = listFiles(root);
  } catch (e) {
    process.stderr.write(`cannot read root: ${e.message}\n`);
    return 2;
  }
  const used = new Set();
  const out = [];
  for (const entry of cfg.include) {
    const re = globToRegex(entry.glob);
    const docs = all.filter((f) => re.test(f)).sort();
    if (!docs.length) {
      process.stderr.write(`configuration error: include glob "${entry.glob}" matches no file\n`);
      return 2;
    }
    for (const doc of docs) {
      let text;
      try {
        text = fs.readFileSync(path.join(root, doc), "utf8");
      } catch (e) {
        process.stderr.write(`cannot read ${doc}: ${e.message}\n`);
        return 2;
      }
      for (const f of checkDocument(text, cfg, doc, entry, used)) {
        out.push(f.code === "MISSING_MENTION" ? `${doc}: MISSING_MENTION ${f.detail}` : `${doc}:${f.line}: ${f.code} ${f.detail}`);
      }
    }
  }
  (cfg.allow ?? []).forEach((a, i) => {
    if (!used.has(i)) out.push(`${a.doc}: STALE_ALLOW ${a.text}`);
  });
  for (const l of out) process.stdout.write(`${l}\n`);
  return out.length ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  process.exit(main(process.argv));
}
