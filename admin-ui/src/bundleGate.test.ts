// Gate logic of EP-100 (decision D-14): pure functions of scripts/bundle-gate.mjs on a synthetic manifest, no build.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { CHUNK_WARN_RAW, computeSets, measure, verdicts, type Manifest, type Size } from "../scripts/bundle-gate.mjs";

const gate = async () => ({ computeSets, measure, verdicts });

// Spec scenario "Synthetic manifest": one entry, two dynamic pages, one shared lazy chunk, one worker.
const manifest: Manifest = {
  "index.html": { file: "assets/index.js", isEntry: true, imports: ["vendor"], dynamicImports: ["src/A.tsx", "src/B.tsx"] },
  vendor: { file: "assets/vendor.js" },
  "src/A.tsx": { file: "assets/A.js", imports: ["shared"] },
  "src/B.tsx": { file: "assets/B.js", imports: ["shared"] },
  shared: { file: "assets/shared.js" }
};
const sizes: Record<string, Size> = {
  "assets/index.js": { raw: 1000, gzip: 400 },
  "assets/vendor.js": { raw: 3000, gzip: 1200 },
  "assets/A.js": { raw: 500, gzip: 200 },
  "assets/B.js": { raw: 700, gzip: 300 },
  "assets/shared.js": { raw: 2000, gzip: 800 },
  "assets/sort.worker.js": { raw: 600, gzip: 250 },
  "assets/index.css": { raw: 100, gzip: 60 }
};

test("synthetic manifest: initial, route, chunk and total equal the hand-computed numbers", async () => {
  const measured = (await gate()).measure(manifest, sizes);
  assert.deepEqual(measured.initialJS, { raw: 4000, gzip: 1600 });
  assert.deepEqual(measured.totalJS, { raw: 7800, gzip: 3150 });
  assert.deepEqual(measured.css, { raw: 100, gzip: 60 });
  assert.deepEqual(measured.chunkJS, { file: "assets/shared.js", raw: 2000, gzip: 800 }); // largest non-initial, worker excluded
});

test("routeJS: initial set + page chunk + its static imports, shared chunk counted once per route, other page not counted", async () => {
  const { routeJS } = (await gate()).measure(manifest, sizes);
  assert.deepEqual(routeJS["src/A.tsx"], { raw: 4000 + 500 + 2000, gzip: 1600 + 200 + 800 });
  assert.deepEqual(routeJS["src/B.tsx"], { raw: 4000 + 700 + 2000, gzip: 1600 + 300 + 800 });
});

test("chunk imported only from a lazy chunk is not a route but still counts in chunkJS and totalJS", async () => {
  const nested: Manifest = { ...manifest, "src/A.tsx": { file: "assets/A.js", imports: ["shared"], dynamicImports: ["src/Inner.tsx"] }, "src/Inner.tsx": { file: "assets/Inner.js" } };
  const measured = (await gate()).measure(nested, { ...sizes, "assets/Inner.js": { raw: 9000, gzip: 3000 } });
  assert.equal("src/Inner.tsx" in measured.routeJS, false);
  assert.equal(measured.chunkJS.file, "assets/Inner.js");
  assert.equal(measured.totalJS.raw, 7800 + 9000);
});

test("workers are excluded from chunkJS", async () => {
  const measured = (await gate()).measure(manifest, { ...sizes, "assets/sort.worker.js": { raw: 99999, gzip: 9999 } });
  assert.equal(measured.chunkJS.file, "assets/shared.js");
});

test("missing manifest import throws Missing manifest import", async () => {
  const broken: Manifest = { ...manifest, "src/A.tsx": { file: "assets/A.js", imports: ["gone"] } };
  const { measure } = await gate();
  assert.throws(() => measure(broken, sizes), /Missing manifest import/);
});

test("limit exceeded: verdict is exit 1 and names the route / chunk metric", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  const budgets = {
    initialJS: { raw: 5000, gzip: 2000 }, totalJS: { raw: 9000, gzip: 4000 }, css: { raw: 200, gzip: 100 },
    routeJS: { raw: 6000, gzip: 3000 }, chunkJS: { raw: 5000, gzip: 2000 }
  };
  const result = verdicts(measured, budgets);
  assert.equal(result.exitCode, 1);
  assert.ok(result.messages.some((message) => message.includes("routeJS.raw") && message.includes("src/B.tsx")));
  assert.equal(verdicts(measured, { ...budgets, routeJS: { raw: 6700, gzip: 3000 } }).exitCode, 0);
});

test("routeJS and chunkJS limits are optional: absent keys are not checked", async () => {
  const { measure, verdicts } = await gate();
  const result = verdicts(measure(manifest, sizes), {
    initialJS: { raw: 5000, gzip: 2000 }, totalJS: { raw: 9000, gzip: 4000 }, css: { raw: 200, gzip: 100 }
  });
  assert.equal(result.exitCode, 0);
});

test("computeSets: initial set holds the entry and static imports, each page is a route, worker-free", async () => {
  const { initial, routes } = (await gate()).computeSets(manifest);
  assert.deepEqual([...initial].sort(), ["assets/index.js", "assets/vendor.js"]);
  assert.deepEqual(Object.keys(routes).sort(), ["src/A.tsx", "src/B.tsx"]);
  assert.ok(routes["src/A.tsx"].has("assets/shared.js") && !routes["src/A.tsx"].has("assets/B.js"));
});

test("a lazy chunk above the warning size warns but does not fail the gate", async () => {
  const { measure, verdicts } = await gate();
  const big = measure(manifest, { ...sizes, "assets/shared.js": { raw: CHUNK_WARN_RAW + 1, gzip: 800 } });
  const result = verdicts(big, { initialJS: { raw: 5000, gzip: 2000 }, totalJS: { raw: 999999, gzip: 4000 }, css: { raw: 200, gzip: 100 } });
  assert.equal(result.exitCode, 0);
  assert.equal(result.warnings.length, 1);
  assert.match(result.warnings[0], /assets\/shared\.js/);
});

test("missing size of an initial file throws Missing initial asset", async () => {
  const { measure } = await gate();
  const rest = { ...sizes };
  delete rest["assets/vendor.js"];
  assert.throws(() => measure(manifest, rest), /Missing initial asset: assets\/vendor\.js/);
});

test("initialJS and totalJS violations name the metric", async () => {
  const { measure, verdicts } = await gate();
  const result = verdicts(measure(manifest, sizes), { initialJS: { raw: 3999, gzip: 2000 }, totalJS: { raw: 7799, gzip: 4000 }, css: { raw: 200, gzip: 100 } });
  assert.deepEqual(result.messages, ["initialJS.raw: 4000 exceeds budget 3999 bytes", "totalJS.raw: 7800 exceeds budget 7799 bytes"]);
});

// EP-111 (spec "No lazy chunk above 120000 bytes raw"): the committed budget file holds a hard per-chunk limit.
const committed = JSON.parse(readFileSync(new URL("../scripts/bundle-budget.json", import.meta.url), "utf8")) as Record<string, Size>;

test("committed bundle-budget.json limits the largest lazy chunk to 120000 raw and 45000 gzip at most", () => {
  assert.ok(committed.chunkJS, "chunkJS is missing in bundle-budget.json");
  assert.ok(committed.chunkJS.raw <= 120000, `chunkJS.raw ${committed.chunkJS.raw} above 120000`);
  assert.ok(committed.chunkJS.gzip <= 45000, `chunkJS.gzip ${committed.chunkJS.gzip} above 45000`);
});

test("a lazy chunk of 120001 bytes raw fails with the exact message, 120000 passes", async () => {
  const { measure, verdicts } = await gate();
  const budgets = { initialJS: { raw: 5000, gzip: 2000 }, totalJS: { raw: 999999, gzip: 99999 }, css: { raw: 200, gzip: 100 }, chunkJS: { raw: 120000, gzip: 45000 } };
  const over = verdicts(measure(manifest, { ...sizes, "assets/shared.js": { raw: 120001, gzip: 800 } }), budgets);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["chunkJS.raw: 120001 exceeds budget 120000 bytes (assets/shared.js)"]);
  const at = verdicts(measure(manifest, { ...sizes, "assets/shared.js": { raw: 120000, gzip: 800 } }), budgets);
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
});
