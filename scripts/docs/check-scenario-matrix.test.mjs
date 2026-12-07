import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { checkMatrix } from "./check-scenario-matrix.mjs";

const SCRIPT = path.join(path.dirname(fileURLToPath(import.meta.url)), "check-scenario-matrix.mjs");

const CONFIG = {
  dropped: [{ change: "EP-01", scenario: "Gone scenario" }],
  allowedFehlt: [{ change: "EP-02", scenario: "Owed test" }],
};

function matrix({ summary = [], total = null, body = [] } = {}) {
  const sum = summary.map(([n, s, c, t, f, p]) => `| ${n} | ${s} | ${c} | ${t} | ${f} | ${p} |`);
  const rows = body.map(([ch, req, sc, st]) => `| ${ch} | ${req} | ${sc} | ${st} |`);
  return [
    "# Scenario matrix",
    "",
    "## Summary",
    "",
    "| Change | Scenarios | Covered | Tagged | fehlt | partial |",
    "|---|---|---|---|---|---|",
    ...sum,
    ...(total ? [`| **Total** | ${total.join(" | ")} |`] : []),
    "",
    "## EP-01 sample",
    "",
    "| Change | Requirement | Scenario | Test (Datei::Name) / Status |",
    "|---|---|---|---|",
    ...rows,
    "",
  ].join("\n");
}

const CLEAN = matrix({
  summary: [
    ["EP-01 first", 1, 1, 0, 0, 0],
    ["EP-02 second", 2, 1, 0, 1, 0],
  ],
  total: [3, 2, 0, 1, 0],
  body: [
    ["EP-01", "Req", "Kept scenario", "Foo::bar"],
    ["EP-02", "Req", "Covered scenario", "Foo::baz"],
    ["EP-02", "Req", "Owed test", "**fehlt** (no test)"],
  ],
});

const codes = (r) => r.map((f) => f.code);

test("passes on a clean fixture", () => {
  assert.deepEqual(checkMatrix(CLEAN, CONFIG), []);
});

test("fails when a dropped row is present", () => {
  const m = CLEAN.replace("| EP-01 | Req | Kept scenario | Foo::bar |", "| EP-01 | Req | Gone scenario | Foo::bar |");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["DROPPED_ROW_PRESENT"]);
});

test("fails when a fehlt row is not in allowedFehlt", () => {
  const m = matrix({
    summary: [
      ["EP-01 first", 2, 1, 0, 1, 0],
      ["EP-02 second", 2, 1, 0, 1, 0],
    ],
    total: [4, 2, 0, 2, 0],
    body: [
      ["EP-01", "Req", "Kept scenario", "Foo::bar"],
      ["EP-01", "Req", "New gap", "**fehlt** (nothing)"],
      ["EP-02", "Req", "Covered scenario", "Foo::baz"],
      ["EP-02", "Req", "Owed test", "**fehlt** (no test)"],
    ],
  });
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["FEHLT_NOT_ALLOWED"]);
});

test("fails when the Summary fehlt column differs from the body count", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |", "| EP-02 second | 2 | 1 | 0 | 0 | 0 |");
  assert.ok(codes(checkMatrix(m, CONFIG)).includes("SUMMARY_FEHLT_MISMATCH"));
});

test("fails when the Total fehlt column differs from the body count", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | 2 | 0 | 2 | 0 |");
  // the same wrong cell is also a column-sum error; both are reported
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["TOTAL_FEHLT_MISMATCH", "TOTAL_SUM_MISMATCH"]);
});

test("fails when a body change has no Summary row but a fehlt row", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |\n", "");
  assert.ok(codes(checkMatrix(m, CONFIG)).includes("SUMMARY_FEHLT_MISMATCH"));
});

test("a partial row that mentions fehlt in prose is not counted", () => {
  const m = CLEAN.replace("Foo::baz", "partial: Foo::baz (the old fehlt row is covered now)");
  assert.deepEqual(checkMatrix(m, CONFIG), []);
});

test("fails when a summary row sits below the Total row, naming the row and line", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 3 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |").replace("| EP-02 | Req | Owed test | **fehlt** (no test) |", "| EP-02 | Req | Owed test | **fehlt** (no test) |\n| EP-03 | Req | Row EP-03 | Foo::EP-03 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["SUMMARY_ROW_AFTER_TOTAL"]);
  assert.equal(r[0].line, 10);
  assert.match(r[0].detail, /EP-03 late/);
  assert.match(r[0].detail, /Total at line 9/);
});

test("a summary row below Total is reported per row even when Total is otherwise right", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 5 | 4 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |\n| EP-04 later | 1 | 1 | 0 | 0 | 0 |").replace("| EP-02 | Req | Owed test | **fehlt** (no test) |", "| EP-02 | Req | Owed test | **fehlt** (no test) |\n| EP-03 | Req | Row EP-03 | Foo::EP-03 |\n| EP-04 | Req | Row EP-04 | Foo::EP-04 |");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)).filter((c) => c === "SUMMARY_ROW_AFTER_TOTAL").length, 2);
});

test("fails when Total differs from the column sum of the summary rows, per column", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 2 | 1 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["TOTAL_SUM_MISMATCH", "TOTAL_SUM_MISMATCH"]);
  assert.match(r[0].detail, /Scenarios: Total says 4, rows sum to 3/);
  assert.match(r[1].detail, /Tagged: Total says 1, rows sum to 0/);
  assert.equal(r[0].line, 9);
});

test("a Total that equals the column sum raises no sum finding", () => {
  assert.ok(!codes(checkMatrix(CLEAN, CONFIG)).includes("TOTAL_SUM_MISMATCH"));
});

test("a row below Total that Total already includes yields only the position finding", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 3 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |").replace("| EP-02 | Req | Owed test | **fehlt** (no test) |", "| EP-02 | Req | Owed test | **fehlt** (no test) |\n| EP-03 | Req | Row EP-03 | Foo::EP-03 |");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["SUMMARY_ROW_AFTER_TOTAL"]);
});

test("a row below Total that Total omits yields the position finding and the sum finding", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | 2 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |").replace("| EP-02 | Req | Owed test | **fehlt** (no test) |", "| EP-02 | Req | Owed test | **fehlt** (no test) |\n| EP-03 | Req | Row EP-03 | Foo::EP-03 |");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["SUMMARY_ROW_AFTER_TOTAL", "TOTAL_SUM_MISMATCH", "TOTAL_SUM_MISMATCH"]);
});

function run(args) {
  return spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8" });
}

function files(m, cfg = CONFIG) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "matrix-"));
  const mf = path.join(dir, "m.md");
  const cf = path.join(dir, "c.json");
  fs.writeFileSync(mf, m);
  fs.writeFileSync(cf, JSON.stringify(cfg));
  return ["--matrix", mf, "--config", cf];
}

test("exit codes: 0 clean, 1 findings, 2 usage", () => {
  assert.equal(run(files(CLEAN)).status, 0);
  const bad = CLEAN.replace("Kept scenario", "Gone scenario");
  const r = run(files(bad));
  assert.equal(r.status, 1);
  assert.match(r.stdout, /DROPPED_ROW_PRESENT/);
  assert.equal(run(["--bogus"]).status, 2);
  assert.equal(run(["--matrix"]).status, 2);
  assert.equal(run(["--matrix", "/nonexistent/m.md", "--config", "/nonexistent/c.json"]).status, 2);
  const [, mf] = files(CLEAN);
  assert.equal(run(["--matrix", mf, "--config", "/nonexistent/c.json"]).status, 2);
});

// EP-155: Total row must exist exactly once, Summary and Total cells must be numbers.
test("fails when the Total row is missing, with one specific finding", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |\n", "");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["TOTAL_ROW_MISSING"]);
  assert.match(r[0].detail, /found 0 Total rows, expected exactly one/);
});

test("fails when the Total row is misspelled, as a missing Total", () => {
  const m = CLEAN.replace("**Total**", "**Totals**");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["TOTAL_ROW_MISSING"]);
});

test("fails when there are two Total rows, naming both lines", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | 2 | 0 | 1 | 0 |\n| **Total** | 3 | 2 | 0 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["TOTAL_ROW_MISSING"]);
  assert.match(r[0].detail, /found 2 Total rows \(lines 9, 10\), expected exactly one/);
  assert.equal(r[0].line, 10);
});

test("a non-numeric Summary cell is named with line, column and value, not NaN", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |", "| EP-02 second | 2 | n/a | 0 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.ok(codes(r).includes("NON_NUMERIC_CELL"));
  const f = r.find((x) => x.code === "NON_NUMERIC_CELL");
  assert.equal(f.line, 8);
  assert.match(f.detail, /EP-02 second: column Covered is "n\/a", expected a whole number/);
  assert.ok(!r.some((x) => /NaN/.test(x.detail)));
});

test("a non-numeric first count in a Summary row is still a Summary row, not silently ignored", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |", "| EP-02 second | two | 1 | 0 | 1 | 0 |");
  const f = checkMatrix(m, CONFIG).find((x) => x.code === "NON_NUMERIC_CELL");
  assert.match(f.detail, /column Scenarios is "two"/);
});

test("a non-numeric Total cell is named with line and column, not NaN", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | x | 0 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["NON_NUMERIC_CELL"]);
  assert.equal(r[0].line, 9);
  assert.match(r[0].detail, /Total: column Covered is "x"/);
});

// EP-156: Summary Scenarios column vs body rows, stale allowedFehlt entries.
test("fails when the Summary Scenarios column differs from the body row count, naming both numbers", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |", "| EP-02 second | 3 | 1 | 0 | 1 | 0 |").replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 2 | 0 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["SUMMARY_SCENARIOS_MISMATCH"]);
  assert.equal(r[0].line, 8);
  assert.match(r[0].detail, /EP-02: Summary says 3, body has 2/);
});

test("fails when a body change has rows but no Summary row", () => {
  const m = CLEAN.replace("| EP-01 first | 1 | 1 | 0 | 0 | 0 |\n", "").replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 2 | 1 | 0 | 1 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["SUMMARY_SCENARIOS_MISMATCH"]);
  assert.match(r[0].detail, /EP-01: no Summary row, body has 1/);
});

test("fails on an allowedFehlt entry that has no fehlt row, naming the entry", () => {
  const cfg = { ...CONFIG, allowedFehlt: [...CONFIG.allowedFehlt, { change: "EP-01", scenario: "Kept scenario" }] };
  const r = checkMatrix(CLEAN, cfg);
  assert.deepEqual(codes(r), ["ALLOWED_FEHLT_STALE"]);
  assert.match(r[0].detail, /EP-01 "Kept scenario" is allowed as fehlt but has no fehlt row; remove it from allowedFehlt/);
});

test("a Total row with the wrong number of columns is a finding, not silently skipped", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | 2 | 0 | 1 |");
  const r = checkMatrix(m, CONFIG);
  assert.ok(r.some((x) => x.code === "TOTAL_ROW_MISSING" && /Total row has 4 columns, expected 5/.test(x.detail)));
});
