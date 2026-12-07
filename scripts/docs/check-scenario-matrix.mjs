#!/usr/bin/env node
// Checker for docs/engineering/routine/SCENARIO-MATRIX.md (change drop-unassertable-process-scenarios-from-specs).
// Fails when a scenario that was removed from the specs is listed again, when a `fehlt` row is not in the
// committed allowed list (a ratchet that only goes down), or when the Summary `fehlt` column differs from the
// body count, when a Summary row sits below the **Total** row, or when **Total** is not the column-wise
// sum of the Summary rows above it. Node built-ins only.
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
  const summary = new Map(); // EP id -> { line, fehlt }
  let total = null;
  const sums = [0, 0, 0, 0, 0];
  const COLS = ["Scenarios", "Covered", "Tagged", "fehlt", "partial"];
  const bodyFehlt = new Map(); // EP id -> count
  let bodyTotal = 0;

  text.split(/\r?\n/).forEach((raw, i) => {
    const cells = splitRow(raw);
    if (!cells) return;
    const line = i + 1;
    if (cells.length === 6 && /^EP-\d+ \S/.test(cells[0]) && /^\d+$/.test(cells[1])) {
      summary.set(cells[0].split(" ")[0], { line, fehlt: Number(cells[4]) });
      // every Summary row counts into the sum, wherever it sits, so a misplaced row is one finding, not two
      for (let k = 0; k < 5; k++) sums[k] += Number(cells[k + 1]);
      if (total) {
        add(line, "SUMMARY_ROW_AFTER_TOTAL", `"${cells[0]}" is below the Total at line ${total.line}; move it above the Total row`);
      }
    } else if (cells.length === 6 && cells[0] === "**Total**") {
      total = { line, fehlt: Number(cells[4]), cols: cells.slice(1).map(Number) };
    } else if (cells.length >= 4 && /^EP-\d+$/.test(cells[0])) {
      const [change, , scenario, status] = cells;
      const key = `${change}\u0000${scenario}`;
      if (dropped.has(key)) add(line, "DROPPED_ROW_PRESENT", `${change} "${scenario}"`);
      if (status.startsWith("**fehlt**")) {
        bodyTotal++;
        bodyFehlt.set(change, (bodyFehlt.get(change) ?? 0) + 1);
        if (!allowed.has(key)) add(line, "FEHLT_NOT_ALLOWED", `${change} "${scenario}"`);
      }
    }
  });

  const ids = new Set([...summary.keys(), ...bodyFehlt.keys()]);
  for (const id of [...ids].sort((a, b) => Number(a.slice(3)) - Number(b.slice(3)))) {
    const s = summary.get(id);
    const b = bodyFehlt.get(id) ?? 0;
    if (!s) add(0, "SUMMARY_FEHLT_MISMATCH", `${id}: no Summary row, body has ${b} fehlt`);
    else if (s.fehlt !== b) add(s.line, "SUMMARY_FEHLT_MISMATCH", `${id}: Summary says ${s.fehlt}, body has ${b}`);
  }
  if (total && total.fehlt !== bodyTotal) {
    add(total.line, "TOTAL_FEHLT_MISMATCH", `Total says ${total.fehlt}, body has ${bodyTotal}`);
  }
  if (total) {
    COLS.forEach((name, k) => {
      if (total.cols[k] !== sums[k]) {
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
