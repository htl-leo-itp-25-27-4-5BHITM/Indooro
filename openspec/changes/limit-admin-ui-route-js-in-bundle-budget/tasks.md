## 0. Preconditions

- [ ] 0.1 EP-100 and EP-111 are merged on `eng/integration` (`admin-ui/scripts/bundle-gate.mjs` has `routeJS` in `OPTIONAL`; `bundle-budget.json` has `chunkJS`). Lane `admin-ui` is free (one writing change at a time).
- [ ] 0.2 Measure on the current `eng/integration`: `cd admin-ui && npm ci && npm run build && npm run check:bundle`. Save the `routeJS` lines. For every route compute limit = measured * 1.1 rounded up to the next 5000 (raw and gzip) and take the larger of this and the table in `design.md`. Note command and date in the PR.

## 1. Tests first (`admin-ui/src/bundleGate.test.ts`)

- [ ] 1.1 Per-route override: synthetic manifest with routes A (limit 7000) and B (limit 9000) and ceiling 9000; a size of 7001 for A fails with `routeJS.raw: 7001 exceeds budget 7000 bytes (route src/A.tsx)`; 7000 passes.
- [ ] 1.2 Fallback: a route without an entry uses the ceiling and adds the warning; above the ceiling it fails.
- [ ] 1.3 Stale entry: warning, exit code 0.
- [ ] 1.4 Invalid entries (`0`, string, above ceiling) throw `Invalid budget: routeJS.routes.<key>.raw`.
- [ ] 1.5 Real-file case: read the committed `../scripts/bundle-budget.json`; assert `routeJS.routes` has the key of every route in the real build (list the 17 keys, same as the table in `design.md`), every entry is at most the ceiling; build a synthetic measurement in which each route equals its committed limit (passes) and `src/ProductsPage.tsx` is limit + 1 (fails with the exact message).
- [ ] 1.6 `admin-ui/src/bundleGateCli.test.ts`: the guard test at line 206 iterates `Object.values(group)` and must skip the nested `routes` object (check `routes` values as positive integers separately); add a pin test: `routeJS.raw <= 405000` and `routeJS.gzip <= 135000` ("a raise needs a TD-id"). Add a CLI case: a small fixture build with a route above its limit exits 1 and prints the route name.
- [ ] 1.7 Run `cd admin-ui && npm test`; the new cases fail, the old ones pass.

## 2. Gate logic (`admin-ui/scripts/bundle-gate.mjs`)

- [ ] 2.1 In `verdicts`, resolve the limit per route (`routes?.[key]?.[metric] ?? ceiling`), validate `routes` entries, add the two warnings (D2 of the design). Keep the message format and the existing `CHUNK_WARN_RAW` warning. `bundle-gate.d.mts`: unchanged unless a type check fails.
- [ ] 2.2 Update the header comment of `bundle-gate.mjs` (one line on `routeJS.routes`).

## 3. Budget file (`admin-ui/scripts/bundle-budget.json`)

- [ ] 3.1 Add `routeJS` with ceiling `raw` 405000, `gzip` 135000 (or the re-measured maximum from 0.2; then use the same numbers in the pin test of 1.6 and in the spec requirement, and say so in the PR) and the 17 entries from `design.md` (or the re-measured ones). Do not change `initialJS`, `totalJS`, `css`, `chunkJS`.
- [ ] 3.2 `cd admin-ui && npm run build && npm run check:bundle`: exit 0, no warning about missing entries.

## 4. Final verification

- [ ] 4.1 `cd admin-ui && npm test && npm run lint && npm run build && npm run check:bundle` all exit 0 (use the script names of `admin-ui/package.json`).
- [ ] 4.2 Negative check by hand: append one 20000-byte comment line to a copy of a page in a scratch build (do not commit), run `npm run check:bundle`, confirm exit 1 naming the route if the growth exceeds the entry, then discard.
- [ ] 4.3 `npx -y @fission-ai/openspec@1.3.1 validate limit-admin-ui-route-js-in-bundle-budget --strict` and `--all --strict`.
- [ ] 4.4 PR text: measurement command and date, the table, "no number above the D-14 values was raised", reason that route values exceed 150000 (they include the initial set, chunk limit stays 120000).
- [ ] 4.5 (Mensch: Team bestaetigt die +10 Prozent und die offenen Fragen 1 und 2 aus design.md.)
