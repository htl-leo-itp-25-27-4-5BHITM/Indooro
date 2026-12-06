import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";
import { parse } from "yaml";
import {
  parseLedger, checkLedger, checkRemovals, checkPathPrefixes, checkRevision, parseRevision, contractDiffers,
} from "./compat-rules.mjs";

const dir = join(dirname(fileURLToPath(import.meta.url)), "fixtures", "compat");
const text = name => readFileSync(join(dir, name), "utf8");
const doc = name => parse(text(name));
const rules = problems => problems.map(p => `${p.rule}:${p.severity}`);
const only = (problems, rule) => problems.filter(p => p.rule === rule);

test("R1: a line that is not METHOD /path message is an error with its line number", () => {
  const problems = checkLedger({ headText: text("ledger-bad-line.txt"), baseText: "" });
  const r1 = only(problems, "R1");
  assert.equal(r1.length, 1);
  assert.equal(r1[0].severity, "error");
  assert.equal(r1[0].line, 3);
});

test("R1: an entry that occurs twice is an error", () => {
  const r1 = only(checkLedger({ headText: text("ledger-duplicate.txt"), baseText: "" }), "R1");
  assert.equal(r1.length, 1);
  assert.match(r1[0].message, /more than once|duplicate/i);
  assert.equal(r1[0].line, 4);
});

test("R1: trailing whitespace is an error", () => {
  const r1 = only(checkLedger({ headText: "# @accepted 2026-10-18 PR #1: long enough reason\nGET /api/x msg \n", baseText: "" }), "R1");
  assert.equal(r1.length, 1);
});

test("a clean ledger has no problems and parses entries with their block", () => {
  const parsed = parseLedger(text("ledger-ok.txt"));
  assert.equal(parsed.entries.length, 2);
  assert.equal(parsed.blocks.length, 2);
  assert.equal(parsed.entries[1].block, parsed.blocks[1].marker);
  assert.equal(parsed.blocks[0].date, "2026-10-18");
  assert.equal(parsed.blocks[0].ref, "PR #162");
  assert.deepEqual(checkLedger({ headText: text("ledger-ok.txt"), baseText: text("ledger-base.txt") }), []);
});

test("R2: an entry above the first marker is an error naming the line", () => {
  const r2 = only(checkLedger({ headText: text("ledger-no-marker.txt"), baseText: "" }), "R2");
  assert.equal(r2.length, 1);
  assert.equal(r2[0].severity, "error");
  assert.equal(r2[0].line, 2);
});

test("R2: the impossible date 2026-02-30 is an error", () => {
  const problems = checkLedger({ headText: text("ledger-bad-date.txt"), baseText: "" });
  assert.ok(only(problems, "R2").some(p => /date/i.test(p.message)));
});

test("R2: a reason shorter than 10 characters is an error", () => {
  const problems = checkLedger({ headText: text("ledger-short-reason.txt"), baseText: "" });
  assert.ok(only(problems, "R2").some(p => /reason/i.test(p.message)));
});

test("R2: a reference that is not 'PR #n' or 'issue #n' is an error", () => {
  const problems = checkLedger({ headText: text("ledger-bad-ref.txt"), baseText: "" });
  assert.ok(only(problems, "R2").length >= 1);
});

test("R3: an entry appended to a block that exists at the base is an error asking for a new marker", () => {
  const r3 = only(checkLedger({ headText: text("ledger-appended-to-old-block.txt"), baseText: text("ledger-base.txt") }), "R3");
  assert.equal(r3.length, 1);
  assert.equal(r3[0].severity, "error");
  assert.match(r3[0].message, /new marker/i);
});

test("R3: a new block with a new entry is accepted", () => {
  assert.deepEqual(checkLedger({ headText: text("ledger-new-block.txt"), baseText: text("ledger-base.txt") }), []);
});

test("R3: entries may be removed from an old block", () => {
  const head = "# header\n# @accepted 2026-10-18 PR #162: layout typing and paging bounds\n";
  assert.deepEqual(checkLedger({ headText: head, baseText: text("ledger-base.txt") }), []);
});

test("R3: a base ledger without markers skips R3", () => {
  const problems = checkLedger({ headText: text("ledger-ok.txt"), baseText: text("ledger-markerless-base.txt") });
  assert.deepEqual(only(problems, "R3"), []);
});

test("R4: removing a live operation is an error that names it, whatever the ledger says", () => {
  const problems = checkRemovals(doc("base.yaml"), doc("head-removed-live-op.yaml"));
  assert.deepEqual(rules(problems), ["R4:error"]);
  assert.match(problems[0].message, /GET \/api\/regions/);
  // the ledger is not an input of the rule: a line naming the operation changes nothing
  const ledgerLine = "GET /api/regions removed the endpoint";
  assert.ok(parseLedger(`# @accepted 2026-10-18 PR #1: long enough reason\n${ledgerLine}\n`).entries.length === 1);
  assert.deepEqual(rules(checkRemovals(doc("base.yaml"), doc("head-removed-live-op.yaml"))), ["R4:error"]);
});

test("R4: removing a deprecated operation is not an error", () => {
  assert.deepEqual(checkRemovals(doc("base.yaml"), doc("head-removed-deprecated-op.yaml")), []);
});

test("R4: unchanged operations produce nothing", () => {
  assert.deepEqual(checkRemovals(doc("base.yaml"), doc("head-same.yaml")), []);
});

test("R5: /api/v1/stores is an error that says v1 is documented without prefix", () => {
  const problems = checkPathPrefixes(doc("head-v1-prefix.yaml"));
  assert.deepEqual(rules(problems), ["R5:error"]);
  assert.match(problems[0].message, /without prefix/);
});

test("R5: /api/v2/stores is accepted", () => {
  assert.deepEqual(checkPathPrefixes(doc("head-v2-path.yaml")), []);
});

test("R5: /api/v0/ is an error", () => {
  assert.deepEqual(rules(checkPathPrefixes(doc("head-v0-prefix.yaml"))), ["R5:error"]);
});

test("R5: unversioned paths are accepted", () => {
  assert.deepEqual(checkPathPrefixes(doc("base.yaml")), []);
});

test("R6: a lowered version is an error", () => {
  assert.deepEqual(rules(checkRevision(doc("base.yaml"), doc("head-version-lowered.yaml"), {})), ["R6:error"]);
});

test("R6: a version that does not match YYYY.MM.DD[.N] is an error", () => {
  assert.ok(rules(checkRevision(doc("base.yaml"), doc("head-version-bad-format.yaml"), {})).includes("R6:error"));
});

test("R6: changed contract with the same version is a warning, an error with strict", () => {
  assert.deepEqual(rules(checkRevision(doc("base.yaml"), doc("head-added-property.yaml"), {})), ["R6:warning"]);
  assert.deepEqual(rules(checkRevision(doc("base.yaml"), doc("head-added-property.yaml"), { strict: true })), ["R6:error"]);
});

test("R6: a comment-only edit reports nothing, even strict", () => {
  assert.deepEqual(checkRevision(doc("base.yaml"), doc("head-comment-only.yaml"), { strict: true }), []);
  assert.equal(contractDiffers(doc("base.yaml"), doc("head-comment-only.yaml")), false);
  assert.equal(contractDiffers(doc("base.yaml"), doc("head-added-property.yaml")), true);
});

test("R6: 2026.10.12.1 is greater than 2026.10.12", () => {
  assert.deepEqual(checkRevision(doc("base.yaml"), doc("head-version-counter.yaml"), { strict: true }), []);
  assert.deepEqual(parseRevision("2026.10.12"), [2026, 10, 12, 0]);
  assert.deepEqual(parseRevision("2026.10.12.1"), [2026, 10, 12, 1]);
  assert.equal(parseRevision("1.2.3"), null);
});
