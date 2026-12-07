// CLI tests of `scripts/check-bundle-budget.mjs` (EP-100): the reader and printer around `scripts/bundle-gate.mjs` (decision D-14 gate).
// The script is a CLI, so each case writes a tiny synthetic `dist/` (manifest + files of known size) to a temp
// directory and runs the script against it. No build is needed.
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { gzipSync } from "node:zlib";

const scriptsDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../scripts");
const script = path.join(scriptsDir, "check-bundle-budget.mjs");
type Budgets = Record<"initialJS" | "totalJS" | "css", { raw: number; gzip: number }> & { routeJS: { raw: number; gzip: number; routes: Record<string, { raw: number; gzip: number }> }; routeOwnJS: { raw: number; gzip: number; routes: Record<string, { raw: number; gzip: number }> } };
const budgets = JSON.parse(readFileSync(path.join(scriptsDir, "bundle-budget.json"), "utf8")) as Budgets;

type ManifestChunk = { file: string; isEntry?: boolean; imports?: string[]; dynamicImports?: string[] };
type Fixture = { manifest: Record<string, ManifestChunk>; files: Record<string, Buffer | string> };

/** Deterministic, practically incompressible bytes, so raw and gzip size are both about `length`. */
function noise(length: number, seed = 1): Buffer {
  const out = Buffer.alloc(length);
  let state = seed >>> 0 || 1;
  for (let index = 0; index < length; index += 1) {
    state ^= state << 13; state >>>= 0;
    state ^= state >>> 17;
    state ^= state << 5; state >>>= 0;
    out[index] = state & 0xff;
  }
  return out;
}

function run(fixture: Fixture) {
  const dist = mkdtempSync(path.join(tmpdir(), "bundle-gate-"));
  try {
    mkdirSync(path.join(dist, ".vite"), { recursive: true });
    writeFileSync(path.join(dist, ".vite/manifest.json"), JSON.stringify(fixture.manifest));
    for (const [name, content] of Object.entries(fixture.files)) {
      mkdirSync(path.dirname(path.join(dist, name)), { recursive: true });
      writeFileSync(path.join(dist, name), content);
    }
    const result = spawnSync(process.execPath, [script, dist], { encoding: "utf8" });
    return { status: result.status, stdout: result.stdout, stderr: result.stderr };
  } finally {
    rmSync(dist, { recursive: true, force: true });
  }
}

function totals(stdout: string) {
  const found: Record<string, { raw: number; gzip: number }> = {};
  for (const match of stdout.matchAll(/^\| \*\*(\w+)\*\* \| \*\*(\d+)\*\* \| \*\*(\d+)\*\* \| \|$/gm)) {
    found[match[1]] = { raw: Number(match[2]), gzip: Number(match[3]) };
  }
  return found;
}

const sized = (length: number, seed: number) => noise(length, seed);
const gz = (content: Buffer) => gzipSync(content).length;

/** Entry + one static import (initial), one lazy page, one worker, one css file. */
function smallFixture(): Fixture {
  return {
    manifest: {
      "index.html": { file: "assets/index.js", isEntry: true, imports: ["vendor"], dynamicImports: ["src/Page.tsx"] },
      vendor: { file: "assets/vendor.js" },
      "src/Page.tsx": { file: "assets/Page.js" }
    },
    files: {
      "assets/index.js": sized(1000, 1),
      "assets/vendor.js": sized(3000, 2),
      "assets/Page.js": sized(500, 3),
      "assets/sort.worker.js": sized(200, 4),
      "assets/index.css": sized(700, 5)
    }
  };
}

test("small fixture: initialJS is the entry and its static imports, totalJS is every js file once, css separate", () => {
  const fixture = smallFixture();
  const result = run(fixture);
  assert.equal(result.status, 0, result.stderr);
  const raw = (name: string) => (fixture.files[name] as Buffer).length;
  const zipped = (name: string) => gz(fixture.files[name] as Buffer);
  const initial = ["assets/index.js", "assets/vendor.js"];
  const allJs = [...initial, "assets/Page.js", "assets/sort.worker.js"];
  assert.deepEqual(totals(result.stdout), {
    initialJS: { raw: initial.reduce((sum, name) => sum + raw(name), 0), gzip: initial.reduce((sum, name) => sum + zipped(name), 0) },
    totalJS: { raw: allJs.reduce((sum, name) => sum + raw(name), 0), gzip: allJs.reduce((sum, name) => sum + zipped(name), 0) },
    css: { raw: raw("assets/index.css"), gzip: zipped("assets/index.css") }
  });
});

test("small fixture: per-file rows mark exactly the initial files and list workers and css", () => {
  const result = run(smallFixture());
  const rows = result.stdout.split("\n").filter((line) => /^\| assets\//.test(line));
  assert.deepEqual(rows.map((row) => row.split(" | ")[0].replace("| ", "")), [
    "assets/Page.js", "assets/index.css", "assets/index.js", "assets/sort.worker.js", "assets/vendor.js"
  ]);
  const initialRows = rows.filter((row) => row.endsWith("| yes |")).map((row) => row.split(" | ")[0].replace("| ", ""));
  assert.deepEqual(initialRows, ["assets/index.js", "assets/vendor.js"]);
  assert.match(result.stdout, /^\| Chunk \| Raw bytes \| Gzip bytes \| Initial JS \|$/m);
});

test("dynamic imports are not followed: a lazy chunk and its own imports stay out of initialJS", () => {
  const fixture = smallFixture();
  fixture.manifest["src/Page.tsx"] = { file: "assets/Page.js", imports: ["shared"] };
  fixture.manifest.shared = { file: "assets/shared.js" };
  fixture.files["assets/shared.js"] = sized(900, 6);
  const result = run(fixture);
  const found = totals(result.stdout);
  assert.equal(found.initialJS.raw, 4000);
  assert.equal(found.totalJS.raw, 1000 + 3000 + 500 + 200 + 900);
});

test("a file shared by two lazy chunks counts once in totalJS", () => {
  const fixture = smallFixture();
  fixture.manifest["src/Other.tsx"] = { file: "assets/Other.js", imports: ["shared"] };
  fixture.manifest["src/Page.tsx"] = { file: "assets/Page.js", imports: ["shared"] };
  fixture.manifest.shared = { file: "assets/shared.js" };
  fixture.manifest["index.html"].dynamicImports = ["src/Page.tsx", "src/Other.tsx"];
  Object.assign(fixture.files, { "assets/Other.js": sized(100, 7), "assets/shared.js": sized(900, 8) });
  assert.equal(totals(run(fixture).stdout).totalJS.raw, 1000 + 3000 + 500 + 200 + 100 + 900);
});

test("css files are not part of initialJS even when listed as the entry's css", () => {
  const fixture = smallFixture();
  (fixture.manifest["index.html"] as ManifestChunk & { css?: string[] }).css = ["assets/index.css"];
  const found = totals(run(fixture).stdout);
  assert.equal(found.initialJS.raw, 4000);
  assert.equal(found.css.raw, 700);
});

test("files in nested directories are measured with a posix relative name", () => {
  const fixture = smallFixture();
  fixture.files["assets/workers/geo.worker.js"] = sized(50, 9);
  const result = run(fixture);
  assert.match(result.stdout, /^\| assets\/workers\/geo\.worker\.js \| 50 \| \d+ \| {2}\|$/m);
});

test("exceeding a raw limit names the metric, size and limit and exits 1", () => {
  for (const group of ["initialJS", "totalJS", "css"] as const) {
    const size = budgets[group].raw + 1;
    const fixture = smallFixture();
    if (group === "css") fixture.files["assets/index.css"] = Buffer.alloc(size, 0x61);
    else if (group === "initialJS") fixture.files["assets/index.js"] = Buffer.alloc(size, 0x61);
    else fixture.files["assets/Page.js"] = Buffer.alloc(size, 0x61);
    const result = run(fixture);
    assert.equal(result.status, 1, group);
    const measured = totals(result.stdout)[group].raw;
    assert.ok(result.stderr.includes(`${group}.raw: ${measured} exceeds budget ${budgets[group].raw} bytes`), `${group}: ${result.stderr}`);
  }
});

test("exceeding a gzip limit alone is reported for that metric only", () => {
  const fixture = smallFixture();
  // Incompressible content: gzip size is just above the gzip limit while raw stays below the raw limit.
  fixture.files["assets/index.css"] = noise(budgets.css.gzip + 100, 11);
  const result = run(fixture);
  assert.equal(result.status, 1);
  assert.match(result.stderr, new RegExp(`css\\.gzip: \\d+ exceeds budget ${budgets.css.gzip} bytes`));
  assert.doesNotMatch(result.stderr, /css\.raw/);
  assert.doesNotMatch(result.stderr, /^\w+JS\./m);
});

test("a value exactly on the limit passes", () => {
  const fixture = smallFixture();
  fixture.files["assets/index.css"] = Buffer.alloc(budgets.css.raw, 0x61);
  const result = run(fixture);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(totals(result.stdout).css.raw, budgets.css.raw);
});

test("a manifest import key that does not exist throws Missing manifest import", () => {
  const fixture = smallFixture();
  fixture.manifest["index.html"].imports = ["vendor", "gone"];
  const result = run(fixture);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Missing manifest import: gone/);
});

test("a manifest without an entry throws", () => {
  const fixture = smallFixture();
  fixture.manifest["index.html"].isEntry = false;
  const result = run(fixture);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Build manifest contains no entry points/);
});

test("an initial file missing from dist throws Missing initial asset", () => {
  const fixture = smallFixture();
  delete fixture.files["assets/vendor.js"];
  const result = run(fixture);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Missing initial asset: assets\/vendor\.js/);
});

test("a build without css throws No assets counted for css", () => {
  const fixture = smallFixture();
  delete fixture.files["assets/index.css"];
  const result = run(fixture);
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /No assets counted for css/);
});

test("bundle-budget.json guard (D-14): initialJS stays at or below 300000 raw and is never raised, totals are positive integers", () => {
  assert.ok(budgets.initialJS.raw <= 300000 && budgets.initialJS.gzip <= 125550);
  for (const group of Object.values(budgets)) {
    for (const [name, value] of Object.entries(group)) {
      if (name === "routes") {
        for (const entry of Object.values(value as Record<string, { raw: number; gzip: number }>)) {
          for (const limit of Object.values(entry)) assert.ok(Number.isSafeInteger(limit) && limit > 0);
        }
        continue;
      }
      assert.ok(Number.isSafeInteger(value) && (value as number) > 0);
    }
  }
});

// EP-100 scenario "Budget file is edited upwards": the review rule (a raise needs a team decision, TD-id) is a human
// step, but any raise, also below the caps above, must change this test in the same pull request, so the reviewer sees
// it and the TD-id requirement. Lower the numbers freely; raise them only with a TD-id named in the pull request.
test("bundle-budget.json pins the committed initialJS values 300000 raw and 100000 gzip: a raise fails here until a TD-id is cited", () => {
  assert.ok(budgets.initialJS.raw <= 300000, `initialJS.raw ${budgets.initialJS.raw} was raised above 300000; needs a TD-id`);
  assert.ok(budgets.initialJS.gzip <= 100000, `initialJS.gzip ${budgets.initialJS.gzip} was raised above 100000; needs a TD-id`);
});

// EP-142: the ceiling is pinned like initialJS. Per-route entries may be lowered freely; a raise of the ceiling needs a TD-id.
test("bundle-budget.json pins the routeJS ceiling at 405000 raw and 135000 gzip: a raise fails here until a TD-id is cited", () => {
  assert.ok(budgets.routeJS.raw <= 405000, `routeJS.raw ${budgets.routeJS.raw} was raised above 405000; needs a TD-id`);
  assert.ok(budgets.routeJS.gzip <= 135000, `routeJS.gzip ${budgets.routeJS.gzip} was raised above 135000; needs a TD-id`);
});

test("a route above its own committed limit exits 1 and names the route", () => {
  const fixture = smallFixture();
  const limit = budgets.routeJS.routes["src/Dashboard.tsx"].raw;
  fixture.manifest["index.html"].dynamicImports = ["src/Dashboard.tsx"];
  fixture.manifest["src/Dashboard.tsx"] = { file: "assets/Dashboard.js" };
  fixture.files["assets/Dashboard.js"] = sized(limit, 7);
  const result = run(fixture);
  assert.equal(result.status, 1, result.stderr);
  assert.match(result.stderr, /routeJS\.raw: \d+ exceeds budget \d+ bytes \(route src\/Dashboard\.tsx\)/);
});

// EP-147: the ceiling of routeOwnJS is pinned like routeJS. Entries may be lowered freely; a raise needs a TD-id.
test("bundle-budget.json pins the routeOwnJS ceiling at 135000 raw and 47000 gzip: a raise fails here until a TD-id is cited", () => {
  assert.ok(budgets.routeOwnJS, "routeOwnJS is missing in bundle-budget.json");
  assert.ok(budgets.routeOwnJS.raw <= 135000, `routeOwnJS.raw ${budgets.routeOwnJS.raw} was raised above 135000; needs a TD-id`);
  assert.ok(budgets.routeOwnJS.gzip <= 47000, `routeOwnJS.gzip ${budgets.routeOwnJS.gzip} was raised above 47000; needs a TD-id`);
});

test("a page whose own bytes are above its own committed limit exits 1, names the group and the route, and prints a routeOwnJS line", () => {
  const fixture = smallFixture();
  const limit = budgets.routeOwnJS.routes["src/Dashboard.tsx"].raw;
  fixture.manifest["index.html"].dynamicImports = ["src/Dashboard.tsx"];
  fixture.manifest["src/Dashboard.tsx"] = { file: "assets/Dashboard.js" };
  fixture.files["assets/Dashboard.js"] = sized(limit + 1, 7);
  const result = run(fixture);
  assert.equal(result.status, 1, result.stderr);
  assert.match(result.stdout, /^\| routeOwnJS src\/Dashboard\.tsx \(1 own files\) \| \d+ \| \d+ \| \|$/m);
  assert.match(result.stderr, new RegExp(`routeOwnJS\\.raw: ${limit + 1} exceeds budget ${limit} bytes \\(route src/Dashboard\\.tsx\\)`));
});
