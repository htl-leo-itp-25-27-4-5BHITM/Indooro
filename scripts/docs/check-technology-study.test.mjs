import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { checkStudy, BANNER, SECTIONS } from "./check-technology-study.mjs";

const SCRIPT = path.join(path.dirname(fileURLToPath(import.meta.url)), "check-technology-study.mjs");

function makeRoot() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "study-"));
  fs.mkdirSync(path.join(root, "docs"), { recursive: true });
  fs.writeFileSync(path.join(root, "docs", "note.md"), "x\n");
  return root;
}

const MATRIX = [
  "| Criterion | BLE RSSI | BLE direction finding | UWB | Wi-Fi round-trip time |",
  "|---|---|---|---|---|",
  "| iPhone support | CoreLocation delivers averaged RSSI [R1] | unknown [source needed] | unknown [source needed] | unknown [source needed] |",
].join("\n");

const REFS = [
  "| Id | Citation | Found in | Status in repo note |",
  "|---|---|---|---|",
  "| R1 | Apple CLBeacon.rssi | `docs/note.md` section 1 | yes |",
  "| R2 | Faragher and Harle 2015 | `docs/note.md` section 2 | abstract |",
].join("\n");

function study(over = {}) {
  const parts = {
    head: `# Positioning technologies compared for Indooro\n${BANNER}\n`,
    s1: "Scope text.",
    s2: "Tags: `[R<n>]` or `[source needed]`. A value like 5 Hz may appear here.",
    s3: "Fingerprinting with one beacon per 30 m2: below 2.6 m at the 95th percentile, abstract level, office testbed [R2]",
    s4: "Criteria list.",
    s5: MATRIX,
    s6: "This study does not change AD-2 or docs/pilot-readiness/hardware/POSITIONING_DECISION.md.",
    s7: "Gap list [source needed]",
    s8: REFS,
    ...over,
  };
  const body = SECTIONS.map((t, i) => `## ${t}\n\n${parts["s" + (i + 1)]}\n`).filter((_, i) => parts["s" + (i + 1)] !== null).join("\n");
  return `${parts.head}\n${body}`;
}

const codes = (fs_) => fs_.map((f) => f.code);

test("complete study is clean", () => {
  const root = makeRoot();
  assert.deepEqual(checkStudy(study(), { repoRoot: root }), []);
});

test("missing section", () => {
  const root = makeRoot();
  const res = checkStudy(study({ s7: null }), { repoRoot: root });
  assert.deepEqual(codes(res), ["MISSING_SECTION"]);
  assert.equal(res[0].detail, "7. Gaps and what would close them");
});

test("missing banner", () => {
  const root = makeRoot();
  const res = checkStudy(study({ head: "# Title\nStatus: something else.\n" }), { repoRoot: root });
  assert.deepEqual(codes(res), ["MISSING_BANNER"]);
});

test("untagged cell", () => {
  const root = makeRoot();
  const m = MATRIX + "\n| Accuracy | about 1 m accuracy | unknown [source needed] | unknown [source needed] | unknown [source needed] |";
  const res = checkStudy(study({ s5: m }), { repoRoot: root });
  assert.ok(codes(res).includes("UNTAGGED_CELL"));
  assert.ok(codes(res).includes("UNTAGGED_FIGURE"));
});

test("unknown ref", () => {
  const root = makeRoot();
  const res = checkStudy(study({ s7: "Gap [R9]" }), { repoRoot: root });
  assert.deepEqual(res.map((f) => `${f.code} ${f.detail}`), ["UNKNOWN_REF R9"]);
});

test("unused and duplicate ref", () => {
  const root = makeRoot();
  const refs = REFS + "\n| R4 | Unused | `docs/note.md` | yes |\n| R2 | Again | `docs/note.md` | yes |";
  const res = checkStudy(study({ s8: refs }), { repoRoot: root }).map((f) => `${f.code} ${f.detail}`);
  assert.ok(res.includes("UNUSED_REF R4"));
  assert.ok(res.includes("DUPLICATE_REF R2"));
});

test("cited file missing", () => {
  const root = makeRoot();
  const refs = REFS.replace("`docs/note.md` section 2", "`docs/engineering/research/gone.md` section 2");
  const res = checkStudy(study({ s8: refs }), { repoRoot: root });
  assert.deepEqual(res.map((f) => `${f.code} ${f.detail}`), ["REF_FILE_MISSING docs/engineering/research/gone.md"]);
});

test("untagged figure", () => {
  const root = makeRoot();
  const res = checkStudy(study({ s3: "UWB reaches 0.3 m" }), { repoRoot: root });
  assert.ok(codes(res).includes("UNTAGGED_FIGURE"));
});

test("tagged figure with condition is clean", () => {
  const root = makeRoot();
  assert.deepEqual(checkStudy(study(), { repoRoot: root }).filter((f) => f.code === "UNTAGGED_FIGURE"), []);
});

test("measurement claim", () => {
  const root = makeRoot();
  const res = checkStudy(study({ s3: "We measured 4 m error with UWB tags in the test room [R2]" }), { repoRoot: root });
  assert.deepEqual(codes(res), ["MEASUREMENT_CLAIM"]);
});

test("price and purchase wording", () => {
  const root = makeRoot();
  for (const s of ["Buy UWB anchors for 50 EUR each", "It costs $20 [R2]", "About €5 [R2]", "We should buy UWB anchors [R2]", "purchase tags [R2]", "Cost 50 EUR [R2]", "Costs 50 euros [R2]", "About £5 [R2]", "40 CHF each [R2]"]) {
    const res = checkStudy(study({ s3: s + (s.includes("[R2]") ? "" : " [R2]") }), { repoRoot: root });
    assert.ok(codes(res).includes("PURCHASE_OR_PRICE"), s);
  }
});

test("missing anchor reference", () => {
  const root = makeRoot();
  const res = checkStudy(study({ s6: "Nothing named here." }), { repoRoot: root });
  assert.deepEqual(codes(res), ["MISSING_ANCHOR_REFERENCE"]);
});

test("negative controls", () => {
  const root = makeRoot();
  // figure in section 2 and 8, in code span, in tagged line, word "order"
  const s2 = "Example value 5 Hz in the rules. Tags `[R<n>]`.";
  const s3 = "Uses `3 m` in code. In this order: 5 Hz [R2]. Rate 1 Hz [R1]";
  const refs = REFS.replace("| yes |", "| yes, 10 s |");
  assert.deepEqual(checkStudy(study({ s2, s3, s8: refs }), { repoRoot: root }), []);
});

test("matrix with wrong column count", () => {
  const root = makeRoot();
  const m = MATRIX + "\n| Cost | a [R1] | b [source needed] |";
  assert.ok(codes(checkStudy(study({ s5: m }), { repoRoot: root })).includes("MATRIX_SHAPE"));
});

test("deterministic", () => {
  const root = makeRoot();
  const bad = study({ s3: "UWB reaches 0.3 m", s7: "Buy UWB anchors [R9]" });
  assert.deepEqual(checkStudy(bad, { repoRoot: root }), checkStudy(bad, { repoRoot: root }));
  const res = checkStudy(bad, { repoRoot: root });
  const sorted = [...res].sort((a, b) => a.line - b.line || a.code.localeCompare(b.code));
  assert.deepEqual(res.map((f) => f.line), sorted.map((f) => f.line));
});

test("CLI exit codes", () => {
  const root = makeRoot();
  const good = path.join(root, "good.md");
  const bad = path.join(root, "bad.md");
  fs.writeFileSync(good, study());
  fs.writeFileSync(bad, study({ s3: "UWB reaches 0.3 m" }));
  const run = (...a) => spawnSync(process.execPath, [SCRIPT, ...a], { encoding: "utf8" });
  const r0 = run(good, "--root", root);
  assert.equal(r0.status, 0);
  assert.equal(r0.stdout, "");
  const r1 = run(bad, "--root", root);
  assert.equal(r1.status, 1);
  assert.match(r1.stdout, /bad\.md:\d+: UNTAGGED_FIGURE/);
  const r1b = run(bad, "--root", root);
  assert.equal(r1.stdout, r1b.stdout);
  const r2 = run();
  assert.equal(r2.status, 2);
  assert.match(r2.stderr, /usage/);
  assert.equal(run(path.join(root, "nope.md")).status, 2);
});
