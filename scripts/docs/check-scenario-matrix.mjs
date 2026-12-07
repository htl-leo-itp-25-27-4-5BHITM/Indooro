#!/usr/bin/env node
// Checker for docs/engineering/routine/SCENARIO-MATRIX.md (change drop-unassertable-process-scenarios-from-specs).
// Fails when a scenario that was removed from the specs is listed again, when a `fehlt` row is not in the
// committed allowed list (a ratchet that only goes down), or when the Summary `fehlt` column differs from the
// body count, when the Summary Scenarios column differs from the body row count, when an allowedFehlt entry
// has no fehlt row, when a Summary row sits below the **Total** row, when the **Total** row is missing or
// duplicated, when a cell is not a whole number, or when **Total** is not the column-wise sum of the
// Summary rows above it. Node built-ins only.
// Usage: node scripts/docs/check-scenario-matrix.mjs [--matrix <file>] [--config <file>]
// Exit 0 clean, 1 findings, 2 usage or unreadable file.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const DEFAULT_MATRIX = path.join(HERE, "..", "..", "docs", "engineering", "routine", "SCENARIO-MATRIX.md");
const DEFAULT_CONFIG = path.join(HERE, "scenario-matrix-check.json");

function splitRow(line) {
  const t = line.trim();
  if (!t.startsWith("|")) return null;
  return t.replace(/^\|/, "").replace(/\|$/, "").split("|").map((c) => c.trim());
}

export function checkMatrix(text, config) {
  const findings = [];
  const add = (line, code, detail) => findings.push({ line, code, detail });
  const dropped = new Set((config.dropped ?? []).map((r) => `${r.change}\u0000${r.scenario}`));
  const allowed = new Set((config.allowedFehlt ?? []).map((r) => `${r.change}\u0000${r.scenario}`));
  const summary = new Map(); // EP id -> { line, scenarios, fehlt }
  const totalRows = []; // every row whose first cell is **Total**
  let total = null;
  const sums = [0, 0, 0, 0, 0];
  const COLS = ["Scenarios", "Covered", "Tagged", "fehlt", "partial"];
  const bodyFehlt = new Map(); // EP id -> count
  const bodyRows = new Map(); // EP id -> count of body rows
  const fehltKeys = new Set();
  let bodyTotal = 0;

  // Reads columns 1..5; a cell that is not a whole number is named, never turned into NaN.
  const readCells = (cells, line, label) => {
    const nums = cells.slice(1).map((c, k) => {
      if (/^\d+$/.test(c)) return Number(c);
      add(line, "NON_NUMERIC_CELL", `${label}: column ${COLS[k]} is "${c}", expected a whole number`);
      return null;
    });
    return nums;
  };

  text.split(/\r?\n/).forEach((raw, i) => {
    const cells = splitRow(raw);
    if (!cells) return;
    const line = i + 1;
    if (cells[0] === "**Total**") totalRows.push(line);
    if (cells.length === 6 && /^EP-\d+ \S/.test(cells[0])) {
      const nums = readCells(cells, line, cells[0]);
      summary.set(cells[0].split(" ")[0], { line, scenarios: nums[0], fehlt: nums[3] });
      // every Summary row counts into the sum, wherever it sits, so a misplaced row is one finding, not two
      for (let k = 0; k < 5; k++) if (nums[k] !== null) sums[k] += nums[k];
      if (total) {
        add(line, "SUMMARY_ROW_AFTER_TOTAL", `"${cells[0]}" is below the Total at line ${total.line}; move it above the Total row`);
      }
    } else if (cells[0] === "**Total**" && cells.length !== 6) {
      add(line, "TOTAL_ROW_MISSING", `Total row has ${cells.length - 1} columns, expected 5 numeric columns`);
    } else if (cells.length === 6 && cells[0] === "**Total**") {
      if (!total) total = { line, cols: readCells(cells, line, "Total") };
      total.fehlt = total.cols[3];
    } else if (cells.length >= 4 && /^EP-\d+$/.test(cells[0])) {
      const [change, , scenario, status] = cells;
      const key = `${change}\u0000${scenario}`;
      bodyRows.set(change, (bodyRows.get(change) ?? 0) + 1);
      if (dropped.has(key)) add(line, "DROPPED_ROW_PRESENT", `${change} "${scenario}"`);
      if (status.startsWith("**fehlt**")) {
        bodyTotal++;
        fehltKeys.add(key);
        bodyFehlt.set(change, (bodyFehlt.get(change) ?? 0) + 1);
        if (!allowed.has(key)) add(line, "FEHLT_NOT_ALLOWED", `${change} "${scenario}"`);
      }
    }
  });

  if (totalRows.length !== 1) {
    add(totalRows.length ? totalRows[1] : 0, "TOTAL_ROW_MISSING",
      `found ${totalRows.length} Total rows${totalRows.length ? ` (lines ${totalRows.join(", ")})` : ""}, expected exactly one "| **Total** |" row with 5 numeric columns`);
  }

  const ids = new Set([...summary.keys(), ...bodyFehlt.keys(), ...bodyRows.keys()]);
  for (const id of [...ids].sort((a, b) => Number(a.slice(3)) - Number(b.slice(3)))) {
    const s = summary.get(id);
    const b = bodyFehlt.get(id) ?? 0;
    const n = bodyRows.get(id) ?? 0;
    if (!s) {
      if (b) add(0, "SUMMARY_FEHLT_MISMATCH", `${id}: no Summary row, body has ${b} fehlt`);
      add(0, "SUMMARY_SCENARIOS_MISMATCH", `${id}: no Summary row, body has ${n} scenario rows`);
      continue;
    }
    if (s.fehlt !== null && s.fehlt !== b) add(s.line, "SUMMARY_FEHLT_MISMATCH", `${id}: Summary says ${s.fehlt}, body has ${b}`);
    if (s.scenarios !== null && s.scenarios !== n) add(s.line, "SUMMARY_SCENARIOS_MISMATCH", `${id}: Summary says ${s.scenarios}, body has ${n}`);
  }
  for (const r of config.allowedFehlt ?? []) {
    if (!fehltKeys.has(`${r.change}\u0000${r.scenario}`)) {
      add(0, "ALLOWED_FEHLT_STALE", `${r.change} "${r.scenario}" is allowed as fehlt but has no fehlt row; remove it from allowedFehlt`);
    }
  }
  if (total && total.fehlt !== null && total.fehlt !== bodyTotal) {
    add(total.line, "TOTAL_FEHLT_MISMATCH", `Total says ${total.fehlt}, body has ${bodyTotal}`);
  }
  if (total) {
    COLS.forEach((name, k) => {
      if (total.cols[k] !== null && total.cols[k] !== sums[k]) {
        add(total.line, "TOTAL_SUM_MISMATCH", `${name}: Total says ${total.cols[k]}, rows sum to ${sums[k]}`);
      }
    });
  }
  return findings;
}

function main(argv) {
  const args = argv.slice(2);
  let matrix = DEFAULT_MATRIX;
  let config = DEFAULT_CONFIG;
  for (let i = 0; i < args.length; i++) {
    if ((args[i] === "--matrix" || args[i] === "--config") && args[i + 1] !== undefined) {
      if (args[i] === "--matrix") matrix = args[++i];
      else config = args[++i];
    } else {
      process.stderr.write("usage: check-scenario-matrix.mjs [--matrix <file>] [--config <file>]\n");
      return 2;
    }
  }
  let text;
  let cfg;
  try {
    text = fs.readFileSync(matrix, "utf8");
    cfg = JSON.parse(fs.readFileSync(config, "utf8"));
  } catch (e) {
    process.stderr.write(`cannot read matrix or config: ${e.message}\n`);
    return 2;
  }
  const findings = checkMatrix(text, cfg);
  for (const f of findings) process.stdout.write(`${matrix}:${f.line}: ${f.code} ${f.detail}\n`);
  return findings.length ? 1 : 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  process.exit(main(process.argv));
}
