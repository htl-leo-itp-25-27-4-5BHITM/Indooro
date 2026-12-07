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
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 3 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |");
  const r = checkMatrix(m, CONFIG);
  assert.deepEqual(codes(r), ["SUMMARY_ROW_AFTER_TOTAL"]);
  assert.equal(r[0].line, 10);
  assert.match(r[0].detail, /EP-03 late/);
  assert.match(r[0].detail, /Total at line 9/);
});

test("a summary row below Total is reported per row even when Total is otherwise right", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 5 | 4 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |\n| EP-04 later | 1 | 1 | 0 | 0 | 0 |");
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
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 4 | 3 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |");
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["SUMMARY_ROW_AFTER_TOTAL"]);
});

test("a row below Total that Total omits yields the position finding and the sum finding", () => {
  const m = CLEAN.replace("| **Total** | 3 | 2 | 0 | 1 | 0 |", "| **Total** | 3 | 2 | 0 | 1 | 0 |\n| EP-03 late | 1 | 1 | 0 | 0 | 0 |");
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
