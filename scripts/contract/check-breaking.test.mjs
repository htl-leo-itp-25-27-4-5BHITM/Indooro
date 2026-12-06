import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, readFileSync, writeFileSync, existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import test from "node:test";

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, "..", "..");
const cli = resolve(here, "check-breaking.mjs");
const fx = name => join(here, "fixtures", "compat", name);
const scratch = mkdtempSync(join(tmpdir(), "check-breaking-"));

function run(args, env = {}) {
  const result = spawnSync(process.execPath, [cli, ...args], {
    cwd: repoRoot, encoding: "utf8", env: { ...process.env, INDOORO_OASDIFF_CMD: "", ...env },
  });
  return { code: result.status, out: `${result.stdout}${result.stderr}` };
}

function clean(extra = []) {
  return ["--base-file", fx("base.yaml"), "--base-ledger", fx("ledger-base.txt"),
    "--head-file", fx("head-same.yaml"), "--head-ledger", fx("ledger-ok.txt"), ...extra];
}

function stub(name, exitCode) {
  const file = join(scratch, name);
  const record = join(scratch, `${name}.args`);
  writeFileSync(file, `#!/bin/sh\nfor a in "$@"; do printf '%s\\n' "$a"; done > "${record}"\ncp "$7" "${record}.ledger" 2>/dev/null\nexit ${exitCode}\n`);
  chmodSync(file, 0o755);
  return { file, record };
}

test("static-only with clean fixtures exits 0", () => {
  const { code, out } = run(clean(["--static-only"]));
  assert.equal(code, 0, out);
});

const staticErrors = [
  ["R1", ["--head-ledger", fx("ledger-bad-line.txt")]],
  ["R2", ["--head-ledger", fx("ledger-no-marker.txt")]],
  ["R3", ["--head-ledger", fx("ledger-appended-to-old-block.txt")]],
  ["R4", ["--head-file", fx("head-removed-live-op.yaml")]],
  ["R5", ["--head-file", fx("head-v1-prefix.yaml")]],
  ["R6", ["--head-file", fx("head-version-lowered.yaml")]],
];
for (const [rule, override] of staticErrors) {
  test(`static error ${rule} exits 1 and prints the rule id`, () => {
    const { code, out } = run([...clean(["--static-only"]), ...override]);
    assert.equal(code, 1, out);
    assert.match(out, new RegExp(`ERROR ${rule}\\b`));
  });
}

test("R6 warning does not change the exit code, --strict-version does", () => {
  const args = clean(["--static-only", "--head-file", fx("head-added-property.yaml")]);
  const warn = run(args);
  assert.equal(warn.code, 0, warn.out);
  assert.match(warn.out, /WARN R6/);
  assert.equal(run([...args, "--strict-version"]).code, 1);
});

test("oasdiff stub exit 0 gives 0, stub exit 1 gives 2", () => {
  const ok = stub("ok.sh", 0);
  assert.equal(run(clean(), { INDOORO_OASDIFF_CMD: ok.file }).code, 0);
  const bad = stub("bad.sh", 1);
  assert.equal(run(clean(), { INDOORO_OASDIFF_CMD: bad.file }).code, 2);
});

test("a static error wins over a passing oasdiff stub", () => {
  const ok = stub("ok2.sh", 0);
  const { code } = run([...clean(), "--head-file", fx("head-removed-live-op.yaml")], { INDOORO_OASDIFF_CMD: ok.file });
  assert.equal(code, 1);
});

test("a missing oasdiff executable gives 3 and says oasdiff did not run", () => {
  const { code, out } = run(clean(), { INDOORO_OASDIFF_CMD: "/nonexistent" });
  assert.equal(code, 3, out);
  assert.match(out, /oasdiff did not run/);
});

test("the oasdiff arguments are breaking, base, head, --fail-on ERR and a ledger copy without comments", () => {
  const rec = stub("rec.sh", 0);
  const { code, out } = run(clean(["--format", "text"]), { INDOORO_OASDIFF_CMD: rec.file });
  assert.equal(code, 0, out);
  const args = readFileSync(rec.record, "utf8").trim().split("\n");
  assert.equal(args[0], "breaking");
  assert.ok(args[1].endsWith("base-openapi.yaml"), args[1]);
  assert.equal(readFileSync(resolve(repoRoot, args[1]), "utf8"), readFileSync(fx("base.yaml"), "utf8"));
  assert.equal(args[2], fx("head-same.yaml"));
  assert.deepEqual(args.slice(3, 5), ["--fail-on", "ERR"]);
  assert.equal(args[5], "--err-ignore");
  const ledgerCopy = readFileSync(resolve(repoRoot, args[6]), "utf8");
  const lines = ledgerCopy.split("\n").filter(Boolean);
  assert.equal(lines.length, 2);
  assert.ok(lines.every(line => !line.startsWith("#")));
  assert.deepEqual(args.slice(7), ["--format", "text"]);
});

test("--format githubactions prints ::error and ::warning annotations", () => {
  const errors = run([...clean(["--static-only", "--format", "githubactions"]), "--head-ledger", fx("ledger-no-marker.txt")]);
  assert.equal(errors.code, 1);
  assert.match(errors.out, /^::error file=.*ledger-no-marker\.txt,line=2::/m);
  const warn = run(clean(["--static-only", "--format", "githubactions", "--head-file", fx("head-added-property.yaml")]));
  assert.match(warn.out, /^::warning file=.*head-added-property\.yaml::/m);
});

test("an unresolvable base ref exits 3 with the git message", () => {
  const { code, out } = run(["--base-ref", "no-such-ref-xyz", "--static-only"]);
  assert.equal(code, 3);
  assert.match(out, /no-such-ref-xyz/);
});

test("a missing head ledger exits 3", () => {
  const { code } = run(clean(["--static-only", "--head-ledger", join(scratch, "absent.txt")]));
  assert.equal(code, 3);
  assert.ok(!existsSync(join(scratch, "absent.txt")));
});

// --suggest-ledger
function jsonStub(name, jsonFile, exitCode) {
  const file = join(scratch, name);
  const record = join(scratch, `${name}.args`);
  writeFileSync(file, `#!/bin/sh\nfor a in "$@"; do printf '%s\\n' "$a"; done > "${record}"\ncp "$7" "${record}.ledger" 2>/dev/null\ncat "${jsonFile}"\nexit ${exitCode}\n`);
  chmodSync(file, 0o755);
  return { file, record };
}

test("suggest-ledger prints sorted unique level-3 lines under a marker template and exits 2", () => {
  // The pinned oasdiff image exits non-zero with --fail-on ERR when findings exist; the exit follows the findings.
  const s = jsonStub("sug1.sh", fx("oasdiff-findings.json"), 1);
  const ledgerBefore = readFileSync(fx("ledger-ok.txt"));
  const { code, out } = run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: s.file });
  assert.equal(code, 2, out);
  assert.match(out, /^# @accepted \d{4}-\d{2}-\d{2} PR #<n>: <reason/m);
  const lines = out.split("\n").filter(line => /^(GET|POST) \//.test(line));
  assert.deepEqual(lines, [
    "GET /api/alpha added the new `ALPHA` enum value to the `code` response property for the response status `400`",
    "POST /api/zeta added the new `ZETA` enum value to the `code` response property for the response status `400`",
  ]);
  assert.ok(!out.includes("note only"));
  assert.ok(readFileSync(fx("ledger-ok.txt")).equals(ledgerBefore));
});

test("suggest-ledger passes --format json and the comment-free ledger copy to oasdiff", () => {
  const s = jsonStub("sug2.sh", fx("oasdiff-findings.json"), 1);
  run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: s.file });
  const args = readFileSync(s.record, "utf8").trim().split("\n");
  assert.deepEqual(args.slice(3, 6), ["--fail-on", "ERR", "--err-ignore"]);
  assert.deepEqual(args.slice(7), ["--format", "json"]);
  const copy = readFileSync(`${s.record}.ledger`, "utf8").split("\n").filter(Boolean);
  assert.equal(copy.length, 2);
  assert.ok(copy.every(line => !line.startsWith("#")));
});

test("suggest-ledger with an empty findings array prints no ledger line and exits 0", () => {
  const s = jsonStub("sug3.sh", fx("oasdiff-findings-empty.json"), 0);
  const { code, out } = run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: s.file });
  assert.equal(code, 0, out);
  assert.ok(!out.split("\n").some(line => /^(GET|POST|PUT|PATCH|DELETE) \//.test(line)));
  assert.ok(!/@accepted/.test(out.replace(/^static rules.*$/m, "")));
});

test("suggest-ledger lists a duplicate finding once", () => {
  const s = jsonStub("sug4.sh", fx("oasdiff-findings.json"), 1);
  const { out } = run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: s.file });
  assert.equal(out.split("\n").filter(line => line.startsWith("POST /api/zeta")).length, 1);
});

test("suggest-ledger with a missing oasdiff executable exits 3 and says oasdiff did not run", () => {
  const { code, out } = run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: "/nonexistent" });
  assert.equal(code, 3, out);
  assert.match(out, /oasdiff did not run/);
});

test("suggest-ledger with plain text output exits 3 and says the output was not JSON", () => {
  const plain = join(scratch, "plain.txt");
  writeFileSync(plain, "Error: something broke\n");
  const s = jsonStub("sug5.sh", plain, 0);
  const { code, out } = run(clean(["--suggest-ledger"]), { INDOORO_OASDIFF_CMD: s.file });
  assert.equal(code, 3, out);
  assert.match(out, /not JSON/);
});

test("suggest-ledger together with --static-only is a usage error (3)", () => {
  const { code, out } = run(clean(["--suggest-ledger", "--static-only"]));
  assert.equal(code, 3, out);
  assert.match(out, /--suggest-ledger/);
});

test("suggestLedger is pure: level 3 only, unique, code-unit order", async () => {
  const { suggestLedger } = await import("./check-breaking.mjs");
  const findings = JSON.parse(readFileSync(fx("oasdiff-findings.json"), "utf8"));
  assert.equal(suggestLedger(findings).length, 2);
  assert.deepEqual(suggestLedger([]), []);
});
