## 0. Preconditions

- [x] 0.1 Check the starting state: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run typecheck` pass; `cd backend/indooro_server && ./mvnw -B test -Dtest='StoreLayoutDraftLifecycleTest'` passes. Record in the PR description.
- [x] 0.2 Check `git log --oneline -5 -- admin-ui/src/editor/LayoutEditor.tsx backend/indooro_server/src/main/java/at/htl/admin/service/StoreLayoutAdminService.java` and rebase on any merged change of EP-12, EP-14 or EP-16 that touches the same files.
- [x] 0.3 Read the rotation sign convention of `define-spatial-store-model` (EP-02) if merged, else use `admin-ui/src/editor/geometry.ts` `elementBounds` as the reference and note it in the PR.
- [x] 0.4 Create branch `eng/add-floorplan-vector-import` from `main`; commit small, push often.
- [ ] 0.5 (Mensch: Team-Entscheid) Ask the team whether the optional PDF stage (section 7) and the dependency `pdfjs-dist` are wanted; record the answer in `design.md` Open Questions. Sections 1 to 6 do not wait for it.

## 1. Fixtures and generator first

- [x] 1.1 Write `admin-ui/scripts/generate-plan-fixtures.mjs`: reads a layout JSON, writes an SVG with root `width`/`height` in mm and `viewBox`, groups `Regale`, `Wände`, `Kassen`, `Eingang`, rotated shelves as `transform="rotate(...)"` rects; no external dependencies. Usage `node scripts/generate-plan-fixtures.mjs <layout.json> <out.svg>`.
- [x] 1.2 Generate and commit `admin-ui/src/editor/fixtures/plans/spar-markt.svg`, `default-layout.svg`, `demo.svg` from the three layouts named in design Test Strategy; add `README.md` in that folder with the command lines.
- [x] 1.3 Hand-write small fixtures in the same folder: `unitless.svg`, `with-curves.svg`, `with-use.svg`, `rotated-30.svg`, `hidden-layer.svg`, and hostile ones `hostile-doctype.svg`, `hostile-external-entity.svg`, `hostile-deep.svg` (generated at test time, not committed if larger than 10 KB), `hostile-script.svg`, `hostile-use-href.svg`, `hostile-nan.svg`.

## 2. XML tokenizer and SVG geometry

- [x] 2.1 `admin-ui/src/editor/floorplanXml.ts`: tokenizer per design decision 2 with all limits and the rejection list; returns a small tree (`name`, `attrs`, `children`) or a typed error `{code, message}`. Tests in `floorplanXml.test.ts`: valid file, comments/CDATA, character references, each rejection, each limit.
- [x] 2.2 `admin-ui/src/editor/floorplanSvg.ts`: transform parsing and composition (`translate`, `scale`, `rotate`, `matrix`; skew unsupported), visibility rules, layer name rule, shape extraction for `rect`, `polygon`, `polyline`, `path` (`M m L l H h V v Z z`), diagnostics counters. Tests `floorplanSvg.test.ts` with the fixtures from 1.2 and 1.3.
- [x] 2.3 Rectangle detection and conversion (decision 4) in `floorplanImport.ts` with the rotation round trip against `geometry.ts` `elementBounds`; tests `floorplanImport.test.ts` for axis aligned, rotated 30 degrees, 90 degrees swap, skewed (rejected), tolerance edges.
- [x] 2.4 Hostile-file tests: every hostile fixture returns its specific error in under 1 s; a generated 6 MiB file and a generated 60 000-element file hit their limits; no `fetch` is called (stub `globalThis.fetch` to throw).

## 3. Scale, classification, snapping

- [x] 3.1 `floorplanScale.ts`: declared-unit scale (`mm`, `cm`, `m`, `in` only), two-point calibration (0.5 to 500 m, distinct points), plan extent, size limits 5..200 warn and >1000 block, origin translation. Tests incl. unitless and `px` cases.
- [x] 3.2 `floorplanClassify.ts`: layer rule table with defaults, size rules, rule ids, `ignore` reasons, determinism test (shuffled input order gives the same proposal set sorted by position).
- [x] 3.3 Snapping in `floorplanImport.ts` (decision 6) with displacement statistics and flags; tests for 1 m, 0.5 m, 0.25 m, off, rotated shapes, minimum size, rotation normalisation.
- [x] 3.4 `floorplanRepeat.ts` (decision 9) with tests: 12 m / 2.4 m gives 5, 201 modules refused, rotated line, gap.
- [x] 3.5 Round-trip test over the three generated plans: import with defaults must reproduce every shelf and wall within one snap step (count equal per kind) and report the maximum displacement; store the numbers in the test as expectations.

## 4. Review panel and editor integration

- [x] 4.1 `floorplanWorker.ts` runs tokenizer plus geometry with a 10 s watchdog in the caller (`worker.terminate()`); a `useFloorplanImport.ts` hook wraps the state machine of decision 7.
- [x] 4.2 `FloorplanImportPanel.tsx`: file chooser (SVG only, 5 MiB check before reading), scale step with confirmation text, layer rule table, proposal table with accept/kind controls and bulk actions, snap selector with displacement summary, preview from parsed geometry, diagnostics list. German strings; keyboard operable; follows existing panel styles (`LayoutEditor.css`).
- [x] 4.3 `LayoutEditor.tsx`: entry button "Grundriss importieren", apply as one command batch (new command type in `model.ts` with reducer test), grid growth confirmation, fresh ids with `newElementId`, pre-apply `validateLayout` and size check, `importPending` state, publish disabled while pending, draft save sends `activate:false` and `importSource` (SHA-256 via `crypto.subtle.digest` of the file bytes).
- [x] 4.4 Make the repeat shelf along line tool accessible while tracing an existing raster underlay.
- [x] 4.5 If `add-layout-reachability-validation` is merged: show its findings for the accepted set in the panel (soft dependency; skip otherwise and say so in the PR).

## 5. Backend guard

- [x] 5.1 `LayoutDtos.LayoutSaveRequest`: add optional `ImportSource importSource` (record with `kind`, `fileName`, `sha256`, `proposalCount`, `acceptedCount`) using a secondary constructor so existing 4-argument call sites compile; bean-validation for lengths and pattern `^[0-9a-f]{64}$`.
- [x] 5.2 `StoreLayoutAdminService.saveLayoutVersion`: when `importSource` is set reject `activate` null/true with `BadRequestException("Importierte Layouts werden nur als Entwurf gespeichert.")` before any write; audit summary and `after` carry the source.
- [x] 5.3 Tests (new `StoreLayoutImportGuardTest`): the three scenarios of the spec, malformed source, legacy first-save activation unchanged.
- [x] 5.4 Update `openspec/specs/shared-api/openapi.yaml` `LayoutSaveRequest` and run `npm run contract:types` and `npm run contract:check` at the repo root; update `admin-ui/src/api` usage.

## 6. Browser tests and documentation

- [x] 6.1 Playwright `admin-ui/tests/browser/editor-floorplan-import.spec.ts`: open generated plan, confirm scale, reject a layer, apply, undo, save draft (route-mocked API as in `editor-plan-import.spec.ts`), publish disabled before save, hostile file shows error and issues no requests, axe check of the panel.
- [x] 6.2 `npm run lint`, `npm run build`, `npm run package:candidate`, `npm run check:bundle` (initial chunk budget unchanged).
- [x] 6.3 Update `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` and `STORE_DATA_ENTRY.md` (German): which files are accepted, how to export an SVG with layers from common tools, what must still be done by hand (category, meter, label, beacons, products, entrance if not recognised).
- [x] 6.4 Add the limits table (file size, nesting, time) to `admin-ui/README.md`.

## 7. Optional PDF stage (only after task 0.5 says yes)

- [ ] 7.1 (Mensch: offen beim Abschluss) Add `pdfjs-dist` at the version current at that day (check the advisory list for script-execution issues and pin a fixed version); no other new dependency.
- [ ] 7.2 (Mensch: offen beim Abschluss) `floorplanPdf.ts`: dynamic import, `isEvalSupported:false`, no XFA, page picker (max 20 pages), operator extraction of `re m l h cm q Q`, 2 000 000 operator cap, 20 s watchdog; produce the same shape structure as `floorplanSvg.ts`; always require calibration.
- [ ] 7.3 (Mensch: offen beim Abschluss) Generate fixture PDFs by a small writer in `generate-plan-fixtures.mjs` (hand-written PDF objects, no library); tests `floorplanPdf.test.ts` for rectangles, curves unsupported, oversize.
- [ ] 7.4 (Mensch: offen beim Abschluss) Playwright case for a PDF fixture and `npm run check:bundle` proving the initial budget is unchanged.

## 8. Real-plan trial

- [ ] 8.1 (Mensch: Team besorgt einen echten Plan als SVG, oder als Vektor-PDF wenn Abschnitt 7 umgesetzt ist) Import it locally, record the number of proposals per kind, the accepted share and the time to a usable draft in the PR description; do not generalise from one plan.

## 9. Verification and hand-over

- [x] 9.1 Run `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run test:browser` and `cd backend/indooro_server && ./mvnw -B verify`.
- [x] 9.2 Run `npm run contract:check` and `npx -y @fission-ai/openspec@1.3.1 validate add-floorplan-vector-import --strict` then `validate --all --strict`.
- [x] 9.3 Tick completed checkboxes; leave (Mensch) items open with a note.
- [x] 9.4 Write the status note in the PR description (what is supported, limits, what stays manual, open decisions) and push on branch `eng/add-floorplan-vector-import`.
