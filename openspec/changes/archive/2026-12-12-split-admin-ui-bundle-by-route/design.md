## Context

Verified 2026-12-06 against `eng/integration` a0e2645e.

- `admin-ui/scripts/check-bundle-budget.mjs` reads `dist/.vite/manifest.json`, marks the entry and its static `imports` as initial, then walks every `.js`/`.css` file in `dist` once. `dynamicImports` are not followed, so lazy chunks count only in `totalJS`. `bundle-budget.json` has `initialJS`, `totalJS`, `css`, each raw and gzip. CI runs it after `npm run package:candidate` (`.github/workflows/ci.yaml` line 220). `docs/ui-quality-gates.md` says: "Do not raise budgets to conceal a regression."
- `vite.config.ts` has `manualChunks` only for `react-vendor` and `onlyExplicitManualChunks: true`; the shared chunks `contracts` (119220 B, editor contracts), `validation` (13783 B) and `_commonjsHelpers` come from Rollup's own splitting.
- `main.tsx` (current): lazy `EditorRoute`, `LegacyEditorRoute`, `RecipesPage`, `AnchorPrintPage`; eager the twelve others (see proposal). `RecipesPage.css`, `LegacyEditorRoute.css`, `AnchorPrintPage.css`, editor CSS stay imported eagerly "in original cascade order"; there is one CSS file (93831 B) so this is independent of JS splitting.
- Measurements (raw / gzip, bytes; command `cd admin-ui && npm run build && npm run check:bundle`, 2026-12-06):

| State | initialJS | totalJS | css |
|---|---:|---:|---:|
| Budget today | 425814 / 125550 | 635000 / 202000 | 94019 / 15448 |
| `eng/integration` | 399851 / 118113 | 634615 / 201666 | 93831 / 14240 |
| All 12 pages lazy (experiment, not committed) | 243972 / 76532 | 640876 / 216170 | 93831 / 14240 |
| Only `ProductsPage` lazy | 356339 / 104951 | 635325 / 203459 | 93831 / 14240 |
| Beacons, StoreDetail, Products lazy | 312838 / 94241 | 636102 / 206514 | 93831 / 14240 |
| Six large pages lazy | 279784 / 85717 | 637781 / 210668 | 93831 / 14240 |

  After the full split the entry chunk `index-*.js` is 22077 B raw (7393 gzip), react-vendor 221779 B, `_commonjsHelpers` 116 B. Largest lazy chunk: `contracts` 119220 B. Page chunks: ProductsPage 42710, StoreDetailPage 20730, BeaconsPage 23730, RecipesPage 29560, AnchorPrintPage 25430, EditorRoute 13482, others below 10000; small shared chunks `readiness` 7961, `productStore` 1543, `DataTable` 1010, `CopyableId` 640, `EmptyState` 310. Heaviest route load after the split: editor = entry 243972 + EditorRoute 13482 + contracts 119220 + validation 13783 = 390457 raw (before: 546336), workers excluded (three workers, 29158 B, are loaded on demand).
- The seven blocked PRs, totalJS raw / gzip each measured on its own branch against `eng/integration` at 634045 / 201380 (`routine/HUMAN-TODO.md`): EP-19 639384 / 203023 (+5339 / +1643), EP-22 638979 / 202473 (+4934 / +1093), EP-23 647856 / 205843 (+13811 / +4463, css 94258), EP-48 643482 / 203857 (+9437 / +2477, css 94407), EP-52 635135 / 201726 (+1090 / +346), EP-55 635609 / 201917 (+1564 / +537). EP-44 needs about 2.7 kB raw (its own estimate); EP-66 (#385, reviewed, not in the D-12 list) needs about 6.3 kB. The six measured sum to +36175 raw / +10559 gzip. Adding them to the split baseline is arithmetic, not a measurement: raw about 677000 (six) or 686000 (eight), gzip about 226700 (six). css: EP-23 (94258) and EP-48 (94407) each exceed the css budget 94019 on their own branch; together they reach about 94834 (93831 + 427 + 576, arithmetic, not measured; the two css additions may overlap).

## Goals / Non-Goals

**Goals**
- Entry chunk holds only the shell; every route page is a lazy chunk.
- Entry protection gets tighter, never looser; every lazy part gets a visible limit so growth stays reviewable.
- One written gate definition the team can decide on, with numbers and consequences for the seven PRs.

**Non-Goals**
- Raising any budget on the routine's own authority (D-12).
- Deciding the `totalJS` rule (TD-17).
- Editing page code, the editor, CSS, workers, `manualChunks` strategy beyond what is measured.
- Load-time or Core Web Vitals claims: the gate stays a size gate (`docs/ui-quality-gates.md`).

## Decisions

### 1. Lazy-load all twelve pages with the same pattern as today
`const X = lazy(() => import("./X").then((module) => ({ default: module.X })))` per page, one `Suspense` already wraps the route switch. Alternative: split by route group (stores, catalogue, admin) to reduce chunk count: rejected, the measured overhead grows with fewer shared chunks only slightly and per-route limits become unclear. Alternative: `React.lazy` with a route table in `routes.ts`: out of scope (`routes.ts` is shared with EP-55 and is a route definition for navigation, not for code).

### 2. Tighten `initialJS`
Measured 243972 / 76532 after the split. Limit = measured + about 3 percent, rounded: 251000 raw / 79000 gzip. Both values are guesses until the implementation measures its own build; the implementer replaces them with measured + at most 5 percent (spec). Eager `ForbiddenIdentity` stays in the entry (2 kB, used on the error path before any page can load).

### 3. New limits `chunkJS` and `routeJS`
`chunkJS`: largest non-initial JS file, excluding the three worker files (they are measured in `totalJS` and are loaded on demand). Measured 119220 / 41643 (`contracts`). Proposed limit 125000 / 44000 (about +5 percent, guess). `routeJS`: per dynamic page, entry set plus page chunk plus its static imports, each file once. Measured maximum (editor) 390457 raw; gzip: 76532 + 4811 + 41643 + 4976 = 127962 (computed from the chunk table, to be re-measured by task 3.3). Proposed limit 410000 / 135000 (guess). Both limits are part of alternatives A and B; alternative C keeps them as report-only because they add nothing to a plain 635000 gate.

### 4. Gate code becomes a pure module
`bundle-gate.mjs` exports `computeSets(manifest)`, `measure(manifest, sizes)` and `verdicts(measured, budgets)`; the CLI only reads files and prints. Reason: the gate has no tests today and this change makes it larger. TypeScript tests under `src/` import it through a `bundle-gate.d.mts` declaration (the `tsconfig.json` includes only `src`, and the `npm test` glob is `src/*.test.ts`), so no `package.json` script or CI file changes (those belong to lane `ci`).

### 5. `totalJS` after the split: three alternatives (team decision TD-17)
`totalJS` counts what is downloaded only if every route is visited. Its value after the split is 640876 / 216170, which fails today's 635000 / 202000 on a branch with no other change. Alternatives:

**A. Replace `totalJS` by per-route and per-chunk limits (report total only).** Gate fails on `initialJS`, `routeJS`, `chunkJS`, `css`; `totalJS` is printed, not checked. Protects what a visitor loads (entry plus one route), and every new lazy chunk is capped. Weakness: many small new chunks are no longer capped as a sum; mitigated by a chunk count limit (open question 2). Consequence for the seven PRs: EP-19, EP-22, EP-44, EP-48, EP-52, EP-55 land inside their page chunks and pass; EP-23 adds 13.8 kB to the editor route (390457 + 13811 = 404268 raw, under the proposed 410000) and passes, but together with EP-19 (editor underlay, +5339) and EP-66 the editor route reaches about 410000 and must be re-measured after rebase: expect one more decision at the second editor change. EP-23 and EP-48 CSS problem unchanged (open question 4).

**B. Keep `totalJS`, re-baseline it with a documented growth allowance.** New limit = measured after the split + the sum of the already finished changes + a stated reserve, for example 640876 + about 45000 = about 686000 raw, rounded up to 690000 (reserve about 0.6 percent; a 5 percent reserve would give about 720000), and gzip 216170 + about 13000 = about 229000, rounded up to 232000 (arithmetic from the table above, guess; the real number is measured after rebasing the seven PRs). Plus `initialJS`, `routeJS`, `chunkJS` as in A. Keeps a sum gate, but this is a raise of the number the owner said not to raise (D-12); it is only acceptable if the team rules that D-12 targeted unexplained raises and that this one is a redefinition tied to the split. Consequence: all seven PRs pass after rebase if the sum stays below the new limit; every later change shrinks the reserve; next review of the allowance named (for example at each release PR to `main`).

**C. Keep `totalJS` unchanged at 635000 / 202000.** This change itself cannot merge green (640876), and the seven PRs need about 36 to 45 kB more, so the team must remove about 6.3 kB (split overhead) plus 36 to 45 kB of code or features first (for example move code of the editor `contracts` chunk into a smaller form, drop features of EP-23 and EP-48, replace the QR library). No lowering of protection, no new rule. Consequence: the seven PRs stay blocked until someone cuts code; the lazy split gives no benefit to the gate; only `initialJS` improves.

Planner's view (not a decision): A or B; C leaves the blockage in place. In both A and B, `initialJS` keeps the protection of the entry chunk that D-12 asks for and gets about 39 percent lower than today.

#### Decision D-14 (replaces TD-17)
Decided 2026-12-06 (`docs/engineering/CLOUD-ROUTINE.md` 3d; the owner delegated it). None of A, B, C verbatim:
- `initialJS`: at most 300000 bytes raw, never raised by the routine. Measured after the split: 243975 raw / 76520 gzip (`cd admin-ui && npm run build && npm run check:bundle`, 2026-12-06). gzip limit 100000 (below the former 125550).
- `totalJS` and `css`: measured value plus 25 percent, rounded up to the next 5000, until the PR that merges the last of the seven blocked changes sets them to measured plus 10 percent rounded up. Measured on the split build: totalJS 640879 / 216109, css 93831 / 14240. Limits: totalJS 805000 / 275000, css 120000 / 20000. Every later raise is a team decision.
- No lazy chunk above 150000 bytes raw without a PR note: implemented as a warning in the gate output (`CHUNK_WARN_RAW`), not as a failure. Largest lazy chunk measured: `contracts` 119220 raw / 41641 gzip.
- `routeJS` is printed per route (largest: editor 390460 raw / 127945 gzip) and checked only if `bundle-budget.json` has a `routeJS` key; same for `chunkJS`. Neither key is set.

### 6. Suspense and tests
The existing fallback `LoadingState` has `role="status"`; a page that also renders its own `LoadingState` for data shows two status regions in sequence, never together. The fallback text differs ("Seite wird geladen …" versus the page text), so `page-states.spec.ts` assertions on the page's own loading text still find it after the chunk arrived; they must be re-run, not assumed (EP-93 notes that spec is already timing-sensitive). `a11y.spec.ts` waits for `networkidle`, which now includes chunk requests.

## Data shapes

`bundle-budget.json` after the change (values proposed, `totalJS` as decided by TD-17):

```json
{
  "initialJS": { "raw": 251000, "gzip": 79000 },
  "routeJS":   { "raw": 410000, "gzip": 135000 },
  "chunkJS":   { "raw": 125000, "gzip": 44000 },
  "totalJS":   { "raw": 635000, "gzip": 202000 },
  "css":       { "raw": 94019, "gzip": 15448 }
}
```

`routeJS` and `chunkJS` are optional keys in the script until the file contains them (older base branches stay valid); a key that is present is validated exactly like today (positive safe integer).

## Error cases

- Manifest without entry, missing chunk or missing initial file: throws as today (kept).
- Dynamic import key missing in the manifest: throws `Missing manifest import`.
- A route chunk not reachable as `dynamicImports` of the entry (for example imported from another lazy chunk): counted in `totalJS` and `chunkJS`, not as a route; the log lists it under "not a route".
- Chunk request fails at runtime (offline, stale deploy with old hashes): `React.lazy` rejects; there is no error boundary today for the four existing lazy routes either. Out of scope; open question 3.

## Risks

- Chunk hash changes on every deploy: a tab left open on an old build fails on the next lazy import. Same as for the four existing lazy routes.
- Playwright timing (design decision 6). Mitigation: run the full `test:browser` locally in the cloud session and in CI before merge.
- Visual tests screenshot after load; a screenshot taken while the fallback is visible would differ. Mitigation: task 3.5 runs `test:visual`; if a baseline changes it is not regenerated silently (D-10).
- The gate change and the code change are one unit; merged separately the gate is red on `eng/integration`. Therefore one PR.

## Migration

None for users. CI: `npm run check:bundle` unchanged command. After merge the seven PRs rebase and re-run `check:bundle`; each reports its own numbers under the new rule.

## Open questions for the team

1. TD-17: which alternative for `totalJS` (A, B or C), with which numbers.
2. Alternative A: add a limit on the number of lazy chunks (for example 40) so that many tiny chunks are visible?
3. Error boundary for failed lazy imports ("Seite konnte nicht geladen werden", reload button) for all route chunks, as its own small change?
4. The `css` budget (94019) also blocks EP-23 and EP-48 together (about 94834, arithmetic): same rule as `totalJS`, or a separate decision?
5. Should EP-66 #385 (needs 6.3 kB) be treated like the seven for the rebase order?
