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
  assert.deepEqual(codes(checkMatrix(m, CONFIG)), ["TOTAL_FEHLT_MISMATCH"]);
});

test("fails when a body change has no Summary row but a fehlt row", () => {
  const m = CLEAN.replace("| EP-02 second | 2 | 1 | 0 | 1 | 0 |\n", "");
  assert.ok(codes(checkMatrix(m, CONFIG)).includes("SUMMARY_FEHLT_MISMATCH"));
});

test("a partial row that mentions fehlt in prose is not counted", () => {
  const m = CLEAN.replace("Foo::baz", "partial: Foo::baz (the old fehlt row is covered now)");
  assert.deepEqual(checkMatrix(m, CONFIG), []);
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
