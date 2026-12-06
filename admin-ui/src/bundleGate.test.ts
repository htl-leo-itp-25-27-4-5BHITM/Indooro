// EP-100 (blocked on TD-17): tests for gate behaviour that does not exist yet. They FAIL on purpose until
// task 2.1 / 2.2 creates `scripts/bundle-gate.mjs`. This file is outside the default `npm test` glob
// (`src/*.test.ts`), so CI stays green. Run it by hand:
//   cd admin-ui && node --import tsx --test tests/bundle-gate/bundle-gate.pending.test.ts
// ASSUMED API (design.md decision 4 names only the function names; shapes below are the test author's guess and
// may be adapted by the implementer of 2.1):
//   measure(manifest, sizes) -> { initialJS, totalJS, css, routeJS: { [routeKey]: Size }, chunkJS: { file, ...Size } }
//   verdicts(measured, budgets) -> { exitCode: 0 | 1, messages: string[] }
//   sizes: { [emittedFile]: { raw, gzip } }; Size = { raw, gzip }
import assert from "node:assert/strict";
import test from "node:test";

type Size = { raw: number; gzip: number };
type Manifest = Record<string, { file: string; isEntry?: boolean; imports?: string[]; dynamicImports?: string[] }>;
type Gate = {
  measure(manifest: Manifest, sizes: Record<string, Size>): {
    initialJS: Size; totalJS: Size; css: Size;
    routeJS: Record<string, Size>; chunkJS: { file: string } & Size;
  };
  verdicts(measured: unknown, budgets: Record<string, Size>): { exitCode: number; messages: string[] };
};
const modulePath = "../../scripts/bundle-gate.mjs"; // variable specifier: tsc and eslint do not resolve it
const gate = (): Promise<Gate> => import(modulePath) as Promise<Gate>;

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
