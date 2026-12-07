## 0. Preconditions

- [x] 0.1 EP-142 (PR #564) is merged on `eng/integration`: `admin-ui/scripts/bundle-gate.mjs` handles `routeJS.routes` (grep `routeLimits`), `bundle-budget.json` has `routeJS`. If not, stop and report `blocked` on EP-142. Lane `admin-ui` is free.
- [ ] 0.2 Re-measure on the current `eng/integration`: `cd admin-ui && npm ci && npm run build && npm run check:bundle`. Save the `routeJS` lines and `initialJS`. Own value = route value minus `initialJS` (raw and gzip). Compute limits with the helper of task 3.1 and take the larger of this and the table in `design.md` per route and metric. Note command and date in the PR.

## 1. Tests first (`admin-ui/src/bundleGate.test.ts`, `admin-ui/src/bundleGateCli.test.ts`)

- [x] 1.1 `measure` on the synthetic manifest of the file: `routeOwnJS["src/A.tsx"]` equals `{ raw: 2500, gzip: 1000 }`, `["src/B.tsx"]` equals `{ raw: 2700, gzip: 1100 }`; for both routes and metrics `routeOwnJS + initialJS == routeJS`.
- [x] 1.2 Override: A limit 2500, B limit 9000, ceiling 9000: A own 2501 fails with `routeOwnJS.raw: 2501 exceeds budget 2500 bytes (route src/A.tsx)`, 2500 passes. Same for gzip.
- [x] 1.3 Fallback and stale entry: warnings with the exact texts of the implementation, exit code 0; above the ceiling a route without entry fails.
- [x] 1.4 Invalid entries (`0`, string, `-1`, `1.5`, `null`, above ceiling) throw `Invalid budget: routeOwnJS.routes.<key>.raw` (and `.gzip`).
- [x] 1.5 Independence: raise the initial files by 20000 bytes in the synthetic sizes; with limits equal to the old own values `verdicts` has no `routeOwnJS` message, while `routeJS` limits at the old values fail.
- [x] 1.6 Optional group: budgets without `routeOwnJS` give no message and no warning; existing "routeJS and chunkJS limits are optional" test unchanged.
- [x] 1.7 Rounding helper (task 3.1, integer arithmetic `Math.ceil((measured * 11) / 10)`, then the step): table test with values 4678 to 6000, 5413 to 6000, 49999 to 55000 (49999 * 1.1 = 54998.9 is at least 50000, so the step of the measured value, 1000, applies: result 55000), 50000 to 55000 (a float `* 1.1` would give 60000 here: the test exists for that), 57033 to 65000, 118838 to 135000, 1 to 1000. Pin the rule by the measured value, not by the result.
- [x] 1.8 Real-file case: read the committed `../scripts/bundle-budget.json`; `routeOwnJS.routes` has the 17 keys of `routeJS.routes`, each entry at most the ceiling and each own limit below its `routeJS` limit; a synthetic measurement with every route at its limit passes, `src/Dashboard.tsx` at limit + 1 fails with the exact message.
- [x] 1.9 `bundleGateCli.test.ts`: the existing guard test (`bundle-budget.json guard (D-14)`, loop over `Object.values(budgets)`) already validates a nested `routes` object of every group, so it covers `routeOwnJS` without change: verify that and add no copy; pin test `routeOwnJS.raw <= 135000` and `routeOwnJS.gzip <= 47000` ("a raise needs a TD-id"); CLI fixture case with a page above its own limit exits 1 and prints the route.
- [x] 1.10 `cd admin-ui && npm test`: new cases fail, old ones pass.

## 2. Gate logic (`admin-ui/scripts/bundle-gate.mjs`, `check-bundle-budget.mjs`)

- [ ] 2.1 `measure()`: add `routeOwnJS` per route (D3). Export the rounding helper `roundLimit(measured)` (D1) from `bundle-gate.mjs` or a new `bundle-limit.mjs` next to it.
- [ ] 2.2 `verdicts()`: handle `routeOwnJS` with the same code path as `routeJS` (iterate over `["routeJS", "routeOwnJS"]`; keep messages, warnings and `Invalid budget:` texts with the group name). Update the header comment (one line on the difference between the two groups). Update `bundle-gate.d.mts`: the `Measured` type lists the groups, add `routeOwnJS: Record<string, Size>` (EP-142 branch, line 4); `npx tsc --noEmit` (script `typecheck` in `admin-ui/package.json`) must pass.
- [ ] 2.3 `check-bundle-budget.mjs`: print one `routeOwnJS` line per route (D4).

## 3. Budget file (`admin-ui/scripts/bundle-budget.json`)

- [ ] 3.1 Compute the 17 limits for raw and gzip with `roundLimit` from the numbers of task 0.2 (script in the scratch directory, not committed; paste the table into the PR). Add `routeOwnJS` with ceiling 135000 raw / 47000 gzip (or the re-measured maximum; then pin test and spec number change together) and the 17 entries. Do not change any other key.
- [ ] 3.2 `cd admin-ui && npm run build && npm run check:bundle`: exit 0, no `routeOwnJS` warning.

## 4. Final verification

- [ ] 4.1 `cd admin-ui && npm test && npm run lint && npm run build && npm run check:bundle` exit 0 (script names as in `admin-ui/package.json`).
- [ ] 4.2 Negative check in a scratch copy, not committed: add a 10000-byte string constant to a small page (for example `Dashboard.tsx`), build, `npm run check:bundle` exits 1 and names `routeOwnJS` and `src/Dashboard.tsx`; add a 30000-byte constant to `src/main.tsx` instead (the entry chunk grows): `initialJS` stays under 300000 (about 275000), every `routeOwnJS` line passes, and `routeJS` fails for the routes with less than 30000 bytes of headroom (for example `src/StoreCreatePage.tsx`, 25387). Discard the scratch copy.
- [ ] 4.3 `npx -y @fission-ai/openspec@1.3.1 validate add-net-of-initial-route-js-to-bundle-budget --strict` and `--all --strict`.
- [ ] 4.4 PR text: measurement command and date, the table, "no existing number was raised", the rounding rule as a decision to confirm, the headroom of the three smallest pages and a pointer to design.md D6 (procedure when the gate fails without a source change).
- [ ] 4.5 (Mensch: Team bestaetigt die Rundungsregel (1000 unter 50000, sonst 5000) und die Fragen 2 bis 4 aus design.md.)
