## Why

EP-142 (`limit-admin-ui-route-js-in-bundle-budget`, PR #564) gives every admin-ui route a limit on the whole route value: initial set plus the page chunk plus its static imports. Every such value contains the initial set (244935 raw / 77113 gzip, `initialJS`), so two things follow (EP-142 `design.md`, section "Measured headroom", and its open question 1):

1. A small page can grow by 25 to 30 KB inside its rounded limit without a failure (`Dashboard` is 5413 bytes of own code and has 29652 bytes of headroom, 5.5 times its own size).
2. Growth of the initial set fails `initialJS` and all 17 route limits at the same time. Several gates then report one cause; none of them names what it measures (lesson 11 of `routine/ORCHESTRATOR-DECISIONS.md`: a number names its measurement).

A route's own bytes (route value minus the initial set) are a separate, smaller quantity. Gating it is about 6 lines in `measure()` plus a second table. EP-142 deliberately left it out because the D-14 rounding (next 5000) would turn a 5413-byte page into a 10000-byte limit, and asked the team for a rounding rule for small numbers first.

Cloud measurement 2026-12-07 (not a team measurement; `cd admin-ui && npm ci && npm run build && npm run check:bundle` on the EP-142 branch `eng/limit-admin-ui-route-js-in-bundle-budget`, which adds only limits, not files): route own JS from 4678 raw (`StoreCreatePage`) to 118838 raw (`EditorRoute`); table in `design.md`.

## What Changes

- `admin-ui/scripts/bundle-gate.mjs`: `measure()` adds the group `routeOwnJS` (per route: sum of the files of the route that are not in the initial set; raw and gzip). `verdicts()` checks it when `bundle-budget.json` has a `routeOwnJS` key, with the same shape as EP-142's `routeJS` (`raw`/`gzip` ceiling plus optional `routes` table), and the same rules: own entry overrides the ceiling, missing entry warns, stale entry warns, invalid entry throws. `routeJS` is unchanged.
- `admin-ui/scripts/bundle-budget.json`: new `routeOwnJS` with a ceiling (135000 raw / 47000 gzip) and 17 entries. Rounding rule (new, proposed here, to be confirmed by the team): measured plus 10 percent, rounded up to the next 1000 bytes when the measured value is below 50000, to the next 5000 bytes at or above 50000 (D-14 keeps 5000 for the large totals).
- `admin-ui/scripts/check-bundle-budget.mjs`: one printed line per route for the new group.
- Tests in `admin-ui/src/bundleGate.test.ts` and `admin-ui/src/bundleGateCli.test.ts`, including a real-file case and a pin of the new ceiling.
- `initialJS`, `totalJS`, `css`, `chunkJS` and EP-142's `routeJS` numbers are not touched.

## Capabilities

### New Capabilities
- (none)

### Modified Capabilities
- `admin-ui-bundle-gate`: defined by the unarchived changes `split-admin-ui-bundle-by-route` (EP-100), extended by EP-111 and EP-142; not yet in `openspec/specs/`, so this change ADDS one requirement (same practice as EP-111 and EP-142).

## Impact

- Files: `admin-ui/scripts/bundle-gate.mjs`, `admin-ui/scripts/bundle-budget.json`, `admin-ui/scripts/check-bundle-budget.mjs`, `admin-ui/scripts/bundle-gate.d.mts` (the `Measured` type gets `routeOwnJS`; check by `npm run typecheck`), `admin-ui/src/bundleGate.test.ts`, `admin-ui/src/bundleGateCli.test.ts`. No page source, no Vite config, no workflow file (CI already runs `npm run check:bundle`).
- Dependencies: EP-142 (hard: this change extends its `routes` handling in `verdicts` and its tests; `status: in-progress`, PR #564). EP-100 and EP-111 are merged. Shared gate: every admin-ui PR runs `check:bundle`; a later legitimate growth of a route entry is a team decision (D-14, `CLOUD-ROUTINE.md` 3d), the routine never raises a number.
- Decision of this planner (lesson 12: delegated decisions are taken and marked): the rounding rule above is specified, not left open; the change is `ready-after-deps`, not `blocked-team`. The rule is listed under "Decisions to confirm by the team" in `design.md`. Reason: the rule affects only new numbers of a new optional group, raises no existing limit, and is cheap to change (one function and one table). Tight headroom of the three smallest pages (587 to 1322 bytes) is accepted with a written procedure for failures without a source change (`design.md` D6).
- Cloud class 1.
- NOT in this change: removing or lowering EP-142's `routeJS` (kept as the whole-route load figure), changing the D-14 formula for `totalJS`/`css`, `pilot-showcase/scripts/check-bundle-budget.mjs`, failing instead of warning for a page without an entry (EP-142 open question 2), page source, Vite config.
