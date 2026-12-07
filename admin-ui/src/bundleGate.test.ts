// Gate logic of EP-100 (decision D-14): pure functions of scripts/bundle-gate.mjs on a synthetic manifest, no build.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { CHUNK_WARN_RAW, computeSets, measure, roundLimit, verdicts, type Manifest, type Size } from "../scripts/bundle-gate.mjs";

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

// EP-142: per-route limits (`routeJS.routes`) override the ceiling `routeJS.raw` / `routeJS.gzip`.
type RouteBudgets = {
  initialJS: Size; totalJS: Size; css: Size;
  routeJS: Size & { routes?: Record<string, unknown> };
};
const base = { initialJS: { raw: 5000, gzip: 2000 }, totalJS: { raw: 99999, gzip: 9999 }, css: { raw: 200, gzip: 100 } };
// Measured: A = 6500 raw / 2600 gzip, B = 6700 raw / 2700 gzip.
const withRoutes = (routes: Record<string, unknown> | undefined, ceiling: Size = { raw: 9000, gzip: 4000 }): RouteBudgets => ({
  ...base, routeJS: routes ? { ...ceiling, routes } : ceiling
});

test("routeJS.routes: an own entry overrides the ceiling, 7001 fails with the exact message, 7000 passes", async () => {
  const { measure, verdicts } = await gate();
  const entries = { "src/A.tsx": { raw: 7000, gzip: 4000 }, "src/B.tsx": { raw: 9000, gzip: 4000 } };
  const grown = (raw: number) => measure(manifest, { ...sizes, "assets/A.js": { raw: raw - 6000, gzip: 200 } });
  const over = verdicts(grown(7001), withRoutes(entries));
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeJS.raw: 7001 exceeds budget 7000 bytes (route src/A.tsx)"]);
  const at = verdicts(grown(7000), withRoutes(entries));
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
  assert.deepEqual(at.warnings, []);
});

test("routeJS.routes: an own gzip entry overrides the gzip ceiling, 2599 fails with the exact message, 2600 passes", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  const over = verdicts(measured, withRoutes({ "src/A.tsx": { raw: 7000, gzip: 2599 }, "src/B.tsx": { raw: 7000, gzip: 4000 } }));
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeJS.gzip: 2600 exceeds budget 2599 bytes (route src/A.tsx)"]);
  const at = verdicts(measured, withRoutes({ "src/A.tsx": { raw: 7000, gzip: 2600 }, "src/B.tsx": { raw: 7000, gzip: 4000 } }));
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
});

test("routeJS.routes: a route without an entry is checked against the ceiling and warns, above the ceiling it fails", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  const entries = { "src/A.tsx": { raw: 7000, gzip: 4000 } };
  const ok = verdicts(measured, withRoutes(entries));
  assert.equal(ok.exitCode, 0);
  assert.deepEqual(ok.warnings, ["warning: route src/B.tsx has no own routeJS limit, checked against the ceiling 9000"]);
  const over = verdicts(measured, withRoutes({ "src/A.tsx": { raw: 6500, gzip: 4000 } }, { raw: 6699, gzip: 4000 }));
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeJS.raw: 6700 exceeds budget 6699 bytes (route src/B.tsx)"]);
});

test("routeJS.routes: an entry for a route that is not in the build warns and keeps exit code 0", async () => {
  const { measure, verdicts } = await gate();
  const entries = { "src/A.tsx": { raw: 7000, gzip: 4000 }, "src/B.tsx": { raw: 7000, gzip: 4000 }, "src/GonePage.tsx": { raw: 7000, gzip: 4000 } };
  const result = verdicts(measure(manifest, sizes), withRoutes(entries));
  assert.equal(result.exitCode, 0);
  assert.deepEqual(result.warnings, ["warning: routeJS.routes has an entry for src/GonePage.tsx but the build has no such route"]);
});

test("routeJS.routes: an invalid entry (0, string, above the ceiling) throws Invalid budget and cannot disable a limit", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  for (const bad of [0, "7000", 9001, -1, 1.5, null]) {
    const budgets = withRoutes({ "src/A.tsx": { raw: bad, gzip: 4000 } });
    assert.throws(() => verdicts(measured, budgets), /Invalid budget: routeJS\.routes\.src\/A\.tsx\.raw/, String(bad));
  }
  assert.throws(() => verdicts(measured, withRoutes({ "src/A.tsx": { raw: 7000, gzip: 4001 } })), /Invalid budget: routeJS\.routes\.src\/A\.tsx\.gzip/);
  assert.throws(() => verdicts(measured, withRoutes({ "src/A.tsx": 7000 })), /Invalid budget: routeJS\.routes\.src\/A\.tsx\.raw/);
});

// Real-file case (EP-142): the committed limits, not a copy of them.
const REAL_ROUTES = [
  "src/StoreCreatePage.tsx", "src/DiagnosticsPage.tsx", "src/Dashboard.tsx", "src/StoresPage.tsx", "src/SearchIndexPage.tsx",
  "src/RegionsPage.tsx", "src/CategoriesPage.tsx", "src/AccessAssignmentsPage.tsx", "src/ReadinessPage.tsx", "src/OffersPage.tsx",
  "src/BeaconsPage.tsx", "src/StoreDetailPage.tsx", "src/RecipesPage.tsx", "src/AnchorPrintPage.tsx", "src/ProductsPage.tsx",
  "src/LegacyEditorRoute.tsx", "src/EditorRoute.tsx"
];
type Committed = RouteBudgets & { routeJS: { routes: Record<string, Size> } };
const real = committed as unknown as Committed;
const synthetic = (overrides: Record<string, Size> = {}) => {
  const routeJS: Record<string, Size> = {};
  const routeOwnJS: Record<string, Size> = {};
  const own = (committed as unknown as { routeOwnJS?: { routes: Record<string, Size> } }).routeOwnJS?.routes ?? {};
  for (const key of REAL_ROUTES) {
    routeJS[key] = overrides[key] ?? { ...real.routeJS.routes[key] };
    if (own[key]) routeOwnJS[key] = { ...own[key] }; // EP-147: own values at their limits, so the routeJS cases stay free of routeOwnJS warnings
  }
  return { initialJS: { raw: 1, gzip: 1 }, totalJS: { raw: 1, gzip: 1 }, css: { raw: 1, gzip: 1 }, routeJS, routeOwnJS, chunkJS: { file: "", raw: 0, gzip: 0 } };
};

test("committed routeJS: an entry for each of the 17 real routes, none above the ceiling", () => {
  assert.ok(real.routeJS, "routeJS is missing in bundle-budget.json");
  assert.deepEqual(Object.keys(real.routeJS.routes).sort(), [...REAL_ROUTES].sort());
  for (const [key, entry] of Object.entries(real.routeJS.routes)) {
    assert.ok(entry.raw <= real.routeJS.raw && entry.gzip <= real.routeJS.gzip, `${key} is above the ceiling`);
  }
});

test("committed routeJS: every route exactly at its limit passes, ProductsPage one byte above fails with the exact message", async () => {
  const { verdicts } = await gate();
  const at = verdicts(synthetic(), real as never);
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
  assert.deepEqual(at.warnings, []);
  const limit = real.routeJS.routes["src/ProductsPage.tsx"];
  const over = verdicts(synthetic({ "src/ProductsPage.tsx": { raw: limit.raw + 1, gzip: limit.gzip } }), real as never);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, [`routeJS.raw: ${limit.raw + 1} exceeds budget ${limit.raw} bytes (route src/ProductsPage.tsx)`]);
});

// EP-147: routeOwnJS = files of a route that are not in the initial set (same shape and rules as routeJS).
type OwnBudgets = typeof base & { routeOwnJS?: Size & { routes?: Record<string, unknown> }; routeJS?: Size & { routes?: Record<string, unknown> } };
// Own sizes of the synthetic manifest: A = 2500 raw / 1000 gzip, B = 2700 raw / 1100 gzip.
const withOwn = (routes: Record<string, unknown> | undefined, ceiling: Size = { raw: 9000, gzip: 4000 }): OwnBudgets => ({
  ...base, routeOwnJS: routes ? { ...ceiling, routes } : ceiling
});
const ownMessages = (messages: string[]) => messages.filter((message) => message.startsWith("routeOwnJS"));

test("routeOwnJS: own bytes of a route are page chunk plus static imports without the initial set, and own + initialJS equals routeJS", async () => {
  const measured = (await gate()).measure(manifest, sizes) as ReturnType<typeof measure> & { routeOwnJS: Record<string, Size> };
  assert.deepEqual(measured.routeOwnJS["src/A.tsx"], { raw: 2500, gzip: 1000 });
  assert.deepEqual(measured.routeOwnJS["src/B.tsx"], { raw: 2700, gzip: 1100 });
  for (const key of ["src/A.tsx", "src/B.tsx"]) {
    for (const metric of ["raw", "gzip"] as const) {
      assert.equal(measured.routeOwnJS[key][metric] + measured.initialJS[metric], measured.routeJS[key][metric], `${key} ${metric}`);
    }
  }
});

test("routeOwnJS.routes: an own entry overrides the ceiling, 2501 fails with the exact message, 2500 passes", async () => {
  const { measure, verdicts } = await gate();
  const entries = { "src/A.tsx": { raw: 2500, gzip: 4000 }, "src/B.tsx": { raw: 9000, gzip: 4000 } };
  const grown = (raw: number) => measure(manifest, { ...sizes, "assets/A.js": { raw: raw - 2000, gzip: 200 } });
  const over = verdicts(grown(2501), withOwn(entries) as never);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeOwnJS.raw: 2501 exceeds budget 2500 bytes (route src/A.tsx)"]);
  const at = verdicts(grown(2500), withOwn(entries) as never);
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
  assert.deepEqual(at.warnings, []);
});

test("routeOwnJS.routes: an own gzip entry overrides the gzip ceiling, 999 fails with the exact message, 1000 passes", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  const over = verdicts(measured, withOwn({ "src/A.tsx": { raw: 9000, gzip: 999 }, "src/B.tsx": { raw: 9000, gzip: 4000 } }) as never);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeOwnJS.gzip: 1000 exceeds budget 999 bytes (route src/A.tsx)"]);
  const at = verdicts(measured, withOwn({ "src/A.tsx": { raw: 9000, gzip: 1000 }, "src/B.tsx": { raw: 9000, gzip: 4000 } }) as never);
  assert.equal(at.exitCode, 0);
  assert.deepEqual(at.messages, []);
});

test("routeOwnJS.routes: a route without an entry warns and uses the ceiling, above the ceiling it fails; a stale entry warns", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  const ok = verdicts(measured, withOwn({ "src/A.tsx": { raw: 3000, gzip: 4000 } }) as never);
  assert.equal(ok.exitCode, 0);
  assert.deepEqual(ok.warnings, ["warning: route src/B.tsx has no own routeOwnJS limit, checked against the ceiling 9000"]);
  const over = verdicts(measured, withOwn({ "src/A.tsx": { raw: 2500, gzip: 4000 } }, { raw: 2699, gzip: 4000 }) as never);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, ["routeOwnJS.raw: 2700 exceeds budget 2699 bytes (route src/B.tsx)"]);
  const stale = verdicts(measured, withOwn({ "src/A.tsx": { raw: 3000, gzip: 4000 }, "src/B.tsx": { raw: 3000, gzip: 4000 }, "src/GonePage.tsx": { raw: 3000, gzip: 4000 } }) as never);
  assert.equal(stale.exitCode, 0);
  assert.deepEqual(stale.warnings, ["warning: routeOwnJS.routes has an entry for src/GonePage.tsx but the build has no such route"]);
});

test("routeOwnJS.routes: an invalid entry (0, string, -1, 1.5, null, above the ceiling) throws Invalid budget", async () => {
  const { measure, verdicts } = await gate();
  const measured = measure(manifest, sizes);
  for (const bad of [0, "3000", 9001, -1, 1.5, null]) {
    const budgets = withOwn({ "src/A.tsx": { raw: bad, gzip: 4000 } });
    assert.throws(() => verdicts(measured, budgets as never), /Invalid budget: routeOwnJS\.routes\.src\/A\.tsx\.raw/, String(bad));
    const gzipBudgets = withOwn({ "src/A.tsx": { raw: 3000, gzip: bad } });
    assert.throws(() => verdicts(measured, gzipBudgets as never), /Invalid budget: routeOwnJS\.routes\.src\/A\.tsx\.gzip/, `gzip ${String(bad)}`);
  }
  assert.throws(() => verdicts(measured, withOwn({ "src/A.tsx": 3000 }) as never), /Invalid budget: routeOwnJS\.routes\.src\/A\.tsx\.raw/);
});

test("routeOwnJS: growth of the initial set fails routeJS but never routeOwnJS", async () => {
  const { measure, verdicts } = await gate();
  const grown = measure(manifest, { ...sizes, "assets/index.js": { raw: 21000, gzip: 8400 } }); // initial +20000 raw
  const budgets = {
    ...base, initialJS: { raw: 99999, gzip: 99999 },
    routeJS: { raw: 9000, gzip: 4000, routes: { "src/A.tsx": { raw: 6500, gzip: 2600 }, "src/B.tsx": { raw: 6700, gzip: 2700 } } },
    routeOwnJS: { raw: 9000, gzip: 4000, routes: { "src/A.tsx": { raw: 2500, gzip: 1000 }, "src/B.tsx": { raw: 2700, gzip: 1100 } } }
  };
  const result = verdicts(grown, budgets as never);
  assert.deepEqual(ownMessages(result.messages), []);
  assert.ok(result.messages.some((message) => message.startsWith("routeJS.raw")), "routeJS must fail");
  assert.deepEqual(result.warnings, []);
});

test("routeOwnJS is optional: a budget without the group gives no message and no warning", async () => {
  const { measure, verdicts } = await gate();
  const result = verdicts(measure(manifest, sizes), { ...base, initialJS: { raw: 5000, gzip: 2000 } } as never);
  assert.equal(result.exitCode, 0);
  assert.deepEqual(result.messages, []);
  assert.deepEqual(result.warnings, []);
});

test("roundLimit: measured + 10 percent in integers, step 1000 below 50000 and 5000 from 50000, chosen by the measured value", () => {
  const table: Array<[number, number]> = [
    [1, 1000], [4678, 6000], [5413, 6000], [49999, 55000], [50000, 55000], [57033, 65000], [118838, 135000]
  ];
  for (const [measured, expected] of table) assert.equal(roundLimit(measured), expected, String(measured));
  assert.equal(roundLimit(9090), 10000); // 9090 * 11 / 10 = 9999 exactly: integer arithmetic
  assert.equal(roundLimit(9091), 11000); // 10000.1 rounds up to 10001, next 1000 is 11000
  // exact multiples of the step stay, one above moves to the next step; the step follows the measured value, not the result
  const more: Array<[number, number]> = [
    [10000, 11000], [45454, 50000], [45455, 51000], [50001, 60000], [54545, 60000], [54546, 65000], [59090, 65000], [59091, 70000], [90909, 100000], [90910, 105000]
  ];
  for (const [measured, expected] of more) assert.equal(roundLimit(measured), expected, String(measured));
  for (let measured = 1; measured <= 200000; measured++) {
    const exact = Math.ceil((measured * 11) / 10);
    const step = measured < 50000 ? 1000 : 5000;
    const expected = exact % step === 0 ? exact : exact + step - (exact % step);
    assert.equal(roundLimit(measured), expected, String(measured));
  }
});

// Real-file case (EP-147): the committed routeOwnJS limits.
type CommittedOwn = { routeJS: { routes: Record<string, Size> }; routeOwnJS: Size & { routes: Record<string, Size> } };
const realOwn = committed as unknown as CommittedOwn;
const syntheticOwn = (overrides: Record<string, Size> = {}) => {
  const result = synthetic();
  for (const [key, size] of Object.entries(overrides)) result.routeOwnJS[key] = size;
  return result;
};

test("committed routeOwnJS: the 17 keys of routeJS.routes, none above the ceiling, each own limit below its routeJS limit", () => {
  assert.ok(realOwn.routeOwnJS, "routeOwnJS is missing in bundle-budget.json");
  assert.deepEqual(Object.keys(realOwn.routeOwnJS.routes).sort(), Object.keys(realOwn.routeJS.routes).sort());
  for (const [key, entry] of Object.entries(realOwn.routeOwnJS.routes)) {
    assert.ok(entry.raw <= realOwn.routeOwnJS.raw && entry.gzip <= realOwn.routeOwnJS.gzip, `${key} is above the ceiling`);
    assert.ok(entry.raw < realOwn.routeJS.routes[key].raw && entry.gzip < realOwn.routeJS.routes[key].gzip, `${key} own limit is not below routeJS`);
  }
});

test("committed routeOwnJS: every route exactly at its limit passes, Dashboard one byte above fails with the exact message", async () => {
  const { verdicts } = await gate();
  const at = verdicts(syntheticOwn() as never, real as never);
  assert.equal(at.exitCode, 0);
  assert.deepEqual(ownMessages(at.messages), []);
  assert.deepEqual(at.warnings, []);
  const limit = realOwn.routeOwnJS.routes["src/Dashboard.tsx"];
  const over = verdicts(syntheticOwn({ "src/Dashboard.tsx": { raw: limit.raw + 1, gzip: limit.gzip } }) as never, real as never);
  assert.equal(over.exitCode, 1);
  assert.deepEqual(over.messages, [`routeOwnJS.raw: ${limit.raw + 1} exceeds budget ${limit.raw} bytes (route src/Dashboard.tsx)`]);
});
