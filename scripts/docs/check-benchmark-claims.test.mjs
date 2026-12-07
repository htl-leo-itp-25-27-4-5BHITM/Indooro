import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { checkDocument } from "./check-benchmark-claims.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SCRIPT = path.join(HERE, "check-benchmark-claims.mjs");
const REPO = path.join(HERE, "..", "..");
const FIX = path.join(HERE, "fixtures", "benchmark-claims");
const PERF_README = "backend/indooro_server/src/test/resources/perf/README.md";
const CORPUS_README = "tools/sim-lab/benchmark/corpus/README.md";

const CONFIG = {
  include: [{ glob: "docs/*.md", requireMention: [] }],
  labels: ["synthetic", "simulated", "synthetisch", "simuliert"],
  allow: [],
};

const fixture = (name) => fs.readFileSync(path.join(FIX, name), "utf8");
const codes = (r) => r.map((f) => f.code);

function run(args) {
  return spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8" });
}

// Builds a temp root with the given documents (relative path -> text) and a config file.
function tree(docs, config = CONFIG) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "bclaims-"));
  for (const [rel, text] of Object.entries(docs)) {
    const p = path.join(dir, rel);
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, text);
  }
  const cf = path.join(dir, "config.json");
  fs.writeFileSync(cf, JSON.stringify(config));
  return { dir, args: ["--root", dir, "--config", cf] };
}

test("Unlabelled latency claim: finding with line, exit 1 and message", () => {
  const r = checkDocument(fixture("unlabelled.md"), CONFIG, "docs/a.md");
  assert.deepEqual(codes(r), ["UNLABELLED_QUANTITY"]);
  assert.equal(r[0].line, 3);
  assert.equal(r[0].detail, '"40 ms"');
  const t = tree({ "docs/a.md": fixture("unlabelled.md") });
  const res = run(t.args);
  assert.equal(res.status, 1);
  assert.match(res.stdout, /docs\/a\.md:3: UNLABELLED_QUANTITY "40 ms"/);
});

test("Labelled quantity in the same paragraph passes", () => {
  assert.deepEqual(checkDocument(fixture("labelled.md"), CONFIG, "docs/a.md"), []);
  assert.equal(run(tree({ "docs/a.md": fixture("labelled.md") }).args).status, 0);
});

test("Counts and code are not claims", () => {
  assert.deepEqual(checkDocument(fixture("counts.md"), CONFIG, "docs/a.md"), []);
});

test("Label in another paragraph does not count", () => {
  const r = checkDocument(fixture("other-paragraph.md"), CONFIG, "docs/a.md");
  assert.deepEqual(codes(r), ["UNLABELLED_QUANTITY"]);
  assert.equal(r[0].line, 5);
});

test("A table is one paragraph: a label in the table covers its cells", () => {
  const t = "| synthetic run | time |\n|---|---|\n| a | 40 ms |\n";
  assert.deepEqual(checkDocument(t, CONFIG, "docs/a.md"), []);
});

test("Units: req/s, msec, milliseconds, 2.5s, concurrent users, case-insensitive", () => {
  for (const [text, match] of [
    ["Throughput is 500 req/s.", "500 req/s"],
    ["It takes 40 msec.", "40 msec"],
    ["It takes 40 milliseconds.", "40 milliseconds"],
    ["It takes 2.5s.", "2.5s"],
    ["It takes 40ms.", "40ms"],
    ["Handles 500 concurrent users.", "500 concurrent users"],
    ["We have 1,200 Users.", "1,200 Users"],
    ["Rate is 30 queries per second.", "30 queries per second"],
    ["Rate is 900 qps.", "900 qps"],
  ]) {
    const r = checkDocument(`# T\n\n${text}\n`, CONFIG, "docs/a.md");
    assert.deepEqual(r.map((f) => f.detail), [`"${match}"`], text);
  }
});

test("Not units: cells, percent, MB, versions, link targets, URLs", () => {
  const t = [
    "A grid of 1000 cells, 90% done, 12 MB, 5 beacons, OpenSearch 2.9.0, 3 queries.",
    "See [x](docs/40ms.md) and https://example.org/40ms/page and v2-40s.",
  ].join("\n");
  assert.deepEqual(checkDocument(t, CONFIG, "docs/a.md"), []);
});

test("CRLF files keep line numbers", () => {
  const r = checkDocument("# T\r\n\r\nSearch answers in 40 ms.\r\n", CONFIG, "docs/a.md");
  assert.equal(r[0].line, 3);
});

test("Disclaimer paragraph deleted: MISSING_MENTION", () => {
  const cfg = { ...CONFIG, include: [{ glob: "docs/*.md", requireMention: ["synthetic", "production"] }] };
  const r = checkDocument("All inputs are synthetic.\n", cfg, "docs/a.md", cfg.include[0]);
  assert.deepEqual(r.map((f) => `${f.code} ${f.detail}`), ["MISSING_MENTION production"]);
  const t = tree({ "docs/a.md": "All inputs are synthetic.\n" }, cfg);
  const res = run(t.args);
  assert.equal(res.status, 1);
  assert.match(res.stdout, /MISSING_MENTION production/);
});

test("Allow entry suppresses a finding and is not stale", () => {
  const cfg = {
    ...CONFIG,
    allow: [{ doc: "docs/a.md", text: "users of the admin UI", reason: "Usability review of the admin UI, not a capacity statement." }],
  };
  const t = tree({ "docs/a.md": "# T\n\n10 users of the admin UI reviewed the layout.\n" }, cfg);
  const res = run(t.args);
  assert.equal(res.status, 0, res.stdout);
  assert.equal(res.stdout, "");
});

test("Allow entry that no longer matches: STALE_ALLOW", () => {
  const cfg = {
    ...CONFIG,
    allow: [{ doc: "docs/a.md", text: "gone sentence", reason: "This sentence was removed a while ago." }],
  };
  const t = tree({ "docs/a.md": "# T\n\nNothing here.\n" }, cfg);
  const res = run(t.args);
  assert.equal(res.status, 1);
  assert.match(res.stdout, /STALE_ALLOW gone sentence/);
});

test("Reason too short: exit 2 naming the entry", () => {
  const cfg = { ...CONFIG, allow: [{ doc: "docs/a.md", text: "abc", reason: "ok" }] };
  const res = run(tree({ "docs/a.md": "# T\n" }, cfg).args);
  assert.equal(res.status, 2);
  assert.match(res.stderr, /abc/);
});

test("Configuration errors: glob without file, unknown key, usage", () => {
  assert.equal(run(tree({ "other/a.md": "x\n" }).args).status, 2);
  assert.equal(run(tree({ "docs/a.md": "x\n" }, { ...CONFIG, bogus: 1 }).args).status, 2);
  assert.equal(run(["--bogus"]).status, 2);
  assert.equal(run(["--root"]).status, 2);
  assert.equal(run(["--config", "/nonexistent/c.json"]).status, 2);
});

test("Probe: the committed perf README and corpus README yield 0 findings", () => {
  const res = run([]);
  assert.equal(res.status, 0, res.stdout + res.stderr);
  assert.equal(res.stdout, "");
});

test("Negative control on the real perf README", () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "bclaims-real-"));
  for (const rel of [PERF_README, CORPUS_README]) {
    const dst = path.join(dir, rel);
    fs.mkdirSync(path.dirname(dst), { recursive: true });
    fs.copyFileSync(path.join(REPO, rel), dst);
  }
  assert.equal(run(["--root", dir]).status, 0);
  const readme = path.join(dir, PERF_README);
  const original = fs.readFileSync(readme, "utf8");
  fs.writeFileSync(readme, `${original}\nThroughput is 500 req/s.\n`);
  const lines = original.split("\n").length + 1;
  const res = run(["--root", dir]);
  assert.equal(res.status, 1);
  assert.match(res.stdout, new RegExp(`README\\.md:${lines + 0}: UNLABELLED_QUANTITY "500 req/s"`));
});

test("Workflow runs the checker and filters the perf resources on pull_request and push", () => {
  const yaml = fs.readFileSync(path.join(REPO, ".github", "workflows", "docs-check.yaml"), "utf8");
  assert.match(yaml, /- name: Benchmark documents\n\s+run: node scripts\/docs\/check-benchmark-claims\.mjs/);
  const pr = yaml.indexOf("pull_request:");
  const push = yaml.indexOf("push:");
  const conc = yaml.indexOf("concurrency:");
  assert.ok(pr >= 0 && push > pr && conc > push);
  for (const section of [yaml.slice(pr, push), yaml.slice(push, conc)]) {
    assert.ok(section.includes("'backend/indooro_server/src/test/resources/perf/**'"));
    assert.ok(section.includes("'tools/**'"));
  }
});

test("URLs and link targets are blanked even where the lookbehind would not save them", () => {
  const t = "See https://example.org/a?delay=40ms and [x](page#t=40ms) here.\n";
  assert.deepEqual(checkDocument(t, CONFIG, "docs/a.md"), []);
});

test("A heading is its own paragraph: a label in the following text does not cover it", () => {
  const r = checkDocument("# Search in 40 ms\nAll inputs are synthetic.\n", CONFIG, "docs/a.md");
  assert.deepEqual(codes(r), ["UNLABELLED_QUANTITY"]);
  assert.equal(r[0].line, 1);
});
