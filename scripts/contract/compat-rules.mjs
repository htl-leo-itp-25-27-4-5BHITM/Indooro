// Static compatibility rules R1-R6 for the shared API contract and the accepted-breaking ledger.
// Pure functions over parsed input; the CLI is check-breaking.mjs. Rules: openspec/specs/contract-compatibility.
// Problem shape: { rule: "R1".."R6", severity: "error" | "warning", line?: number, message: string }.
const METHODS = ["get", "put", "post", "delete", "options", "head", "patch", "trace"];
const ENTRY = /^(GET|PUT|POST|PATCH|DELETE|HEAD|OPTIONS) \/\S* \S.*$/;
const MARKER_PREFIX = "# @accepted";
const MARKER = /^# @accepted (\d{4}-\d{2}-\d{2}) ((?:PR|issue) #\d+): (.*)$/;
const MIN_REASON = 10;

function validDate(value) {
  const [y, m, d] = value.split("-").map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d;
}

export function parseLedger(text) {
  const entries = [];
  const blocks = [];
  const problems = [];
  const seen = new Map();
  let current = null;
  (text ?? "").split("\n").forEach((raw, index) => {
    const line = index + 1;
    const content = raw.replace(/\r$/, "");
    if (content.trim() === "") return;
    if (content.startsWith("#")) {
      if (!content.startsWith(MARKER_PREFIX)) return;
      const match = MARKER.exec(content.trimEnd());
      const block = { marker: content.trimEnd(), line, date: null, ref: null, reason: null };
      blocks.push(block);
      current = block;
      if (!match) {
        problems.push({ rule: "R2", severity: "error", line, message: `marker must read "# @accepted <YYYY-MM-DD> <PR|issue> #<number>: <reason>": ${content}` });
        return;
      }
      [, block.date, block.ref, block.reason] = match;
      if (!validDate(block.date)) {
        problems.push({ rule: "R2", severity: "error", line, message: `marker date ${block.date} is not a calendar date` });
      }
      if (block.reason.trim().length < MIN_REASON) {
        problems.push({ rule: "R2", severity: "error", line, message: `marker reason must have at least ${MIN_REASON} characters` });
      }
      return;
    }
    if (content !== content.trimEnd()) {
      problems.push({ rule: "R1", severity: "error", line, message: "entry has trailing whitespace" });
    }
    const match = ENTRY.exec(content.trimEnd());
    if (!match) {
      problems.push({ rule: "R1", severity: "error", line, message: `entry must read "METHOD /path <oasdiff message>": ${content}` });
      return;
    }
    if (seen.has(content)) {
      problems.push({ rule: "R1", severity: "error", line, message: `entry occurs more than once (first on line ${seen.get(content)}): ${content}` });
    } else {
      seen.set(content, line);
    }
    const [method, path] = content.split(" ", 2);
    entries.push({ line, text: content, method, path, block: current ? current.marker : null });
    if (!current) {
      problems.push({ rule: "R2", severity: "error", line, message: `entry is not below an "# @accepted" marker: ${content}` });
    }
  });
  return { entries, blocks, problems };
}

export function checkLedger({ headText, baseText }) {
  const head = parseLedger(headText);
  const problems = [...head.problems];
  const base = parseLedger(baseText);
  if (base.blocks.length === 0) return problems; // first run after the restructuring: R3 skipped
  const baseEntries = new Set(base.entries.map(entry => entry.text));
  const baseMarkers = new Set(base.blocks.map(block => block.marker));
  for (const entry of head.entries) {
    if (baseEntries.has(entry.text)) continue;
    if (entry.block && baseMarkers.has(entry.block)) {
      problems.push({
        rule: "R3", severity: "error", line: entry.line,
        message: `new entry below the existing block "${entry.block}"; existing blocks are closed, add a new marker line for this change: ${entry.text}`,
      });
    }
  }
  return problems;
}

export function operationsOf(doc) {
  const ops = new Map();
  for (const [path, item] of Object.entries(doc?.paths ?? {})) {
    for (const [method, op] of Object.entries(item ?? {})) {
      if (METHODS.includes(method)) ops.set(`${method.toUpperCase()} ${path}`, op ?? {});
    }
  }
  return ops;
}

export function checkRemovals(baseDoc, headDoc) {
  const head = operationsOf(headDoc);
  const problems = [];
  for (const [key, op] of operationsOf(baseDoc)) {
    if (head.has(key) || op.deprecated === true) continue;
    problems.push({
      rule: "R4", severity: "error",
      message: `${key} was removed but is not deprecated at the base; add the replacement under a new version or mark the operation deprecated in a first change, keep it for the Sunset period, remove it in a later change`,
    });
  }
  return problems;
}

export function checkPathPrefixes(headDoc) {
  const problems = [];
  for (const path of Object.keys(headDoc?.paths ?? {})) {
    const match = /^\/api\/v(\d+)(\/|$)/.exec(path);
    if (match && Number(match[1]) < 2) {
      problems.push({
        rule: "R5", severity: "error",
        message: `${path}: v1 is documented without prefix (served under /api/ and /api/v1/ by the alias); explicit prefixes start at /api/v2/`,
      });
    }
  }
  return problems;
}

export function parseRevision(value) {
  const match = /^(\d{4})\.(\d{2})\.(\d{2})(?:\.(\d+))?$/.exec(String(value ?? ""));
  return match ? [Number(match[1]), Number(match[2]), Number(match[3]), Number(match[4] ?? 0)] : null;
}

function compareTuples(a, b) {
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return a[i] < b[i] ? -1 : 1;
  return 0;
}

function withoutVersion(doc) {
  const copy = JSON.parse(JSON.stringify(doc ?? {}));
  if (copy.info) delete copy.info.version;
  return copy;
}

function deepEqual(a, b) {
  if (a === b) return true;
  if (typeof a !== "object" || typeof b !== "object" || a === null || b === null) return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const keysA = Object.keys(a);
  const keysB = Object.keys(b);
  return keysA.length === keysB.length && keysA.every(key => Object.hasOwn(b, key) && deepEqual(a[key], b[key]));
}

export function contractDiffers(baseDoc, headDoc) {
  return !deepEqual(withoutVersion(baseDoc), withoutVersion(headDoc));
}

export function checkRevision(baseDoc, headDoc, { strict = false } = {}) {
  const headValue = headDoc?.info?.version;
  const head = parseRevision(headValue);
  if (!head) {
    return [{ rule: "R6", severity: "error", message: `info.version "${headValue}" must match YYYY.MM.DD or YYYY.MM.DD.N` }];
  }
  const base = parseRevision(baseDoc?.info?.version);
  if (!base) return []; // base has no valid revision: nothing to compare against
  const order = compareTuples(head, base);
  if (order < 0) {
    return [{ rule: "R6", severity: "error", message: `info.version ${headValue} is lower than ${baseDoc.info.version} at the base` }];
  }
  if (order === 0 && contractDiffers(baseDoc, headDoc)) {
    return [{ rule: "R6", severity: strict ? "error" : "warning", message: `the contract changed but info.version is still ${headValue}; raise it` }];
  }
  return [];
}
