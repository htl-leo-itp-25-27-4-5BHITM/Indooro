## 0. Preconditions

- [x] 0.1 Create branch `eng/add-editor-bulk-editing-and-templates` from `eng/integration`. Check `git log --oneline -- admin-ui/src/editor/LayoutEditor.tsx admin-ui/src/editor/model.ts` and the open `eng/*` PRs (`gh pr list --state open --search "head:eng/"`): if EP-12, EP-13, EP-19, EP-20, EP-24 or EP-54 changed these files, read their diffs first and adapt the line anchors named below (names of functions are stable, line numbers are not).
- [x] 0.2 Baseline: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run typecheck && npm run lint` pass; record the test counts in the PR.
- [x] 0.3 Confirm the facts of design.md: `grep -n "selectedId" admin-ui/src/editor/*.ts admin-ui/src/editor/*.tsx` lists only `model.ts`, `LayoutEditor.tsx`, `editor-edge-cases.test.ts` (plus any new reader; extend task 1.2 for it), and `grep -n "createMany" admin-ui/src -r` shows only `model.ts`, `LayoutEditor.tsx` (`importPlan`) and tests.

## 1. Model: selection and group commands (tests first)

- [x] 1.1 In `admin-ui/src/editor/editor.test.ts` (or a new flat file `admin-ui/src/editor/selection.test.ts`; `npm test` globs `src/editor/*.test.ts`) write failing tests: `selectedId` equals the last of `selectedIds` after `selectElement`, `selectMany`, `toggleSelection`, `selectAll`; unknown ids are dropped; undo/redo keep only existing ids; `delete` and `deleteMany` remove ids from the selection; selection changes leave `past` unchanged.
- [x] 1.2 Write failing tests for `moveMany` (shape kept, snapped delta, clamp at all four borders, already out-of-bounds group can move inward, locked skipped, all locked returns the same state object, one history entry, fractional coordinates keep their fraction), `align` (six modes with rotated and unrotated elements using `elementBounds`, locked as reference, fewer than two elements and no-op return the same state), `deleteMany` (locked skipped), `createMany` with `select: true` (selection equals added ids; without the flag the selection is unchanged).
- [x] 1.3 Implement in `admin-ui/src/editor/model.ts`: `selectedIds` in `EditorState`, helper `withSelection`, `createEditorState`/`replaceDocument` start with `[]`, update `create`, `duplicate`, `delete`, `undo`, `redo`, exported `selectMany`, `toggleSelection`, `selectAll`, `clampGroupDelta`, commands `moveMany`, `deleteMany`, `align`, optional `select` on `createMany`, exported `newElementIds(document, count)` (same id rule as `freshNumericId`, unique in the batch). Make existing tests green unchanged.
- [x] 1.4 Run `cd admin-ui && npm test` and `npm run typecheck`.

## 2. Copies and templates (pure modules, tests first)

- [x] 2.1 Write failing tests `admin-ui/src/editor/selection.test.ts` for `prepareCopies` in `admin-ui/src/editor/selection.ts`: new unique numeric ids, unlocked, shift per paste number, group clamp at the border and at a corner, beacons skipped and counted, anchors get `A<n>` unique across the batch, shelf copies lose `layoutCode` and `productPositions`, shelf sections are the lowest unused per code across document and batch with `category` and `meter` consistent, shelf without category stays without, other fields (colour, label, rotation) kept, source elements not mutated, `validateLayout` on document plus copies reports no `shelf-address-duplicate`, `anchor-duplicate`, `element-duplicate`.
- [x] 2.2 Implement `prepareCopies` using `shelfMetadata`, `shelfMetadataChanges`, `nextAnchorId` from `metadata.ts` and `clampGroupDelta` from `model.ts`.
- [x] 2.3 Write failing tests `admin-ui/src/editor/shelfTemplates.test.ts` for `buildShelfRow` covering every scenario of the spec: wall shelf numbering, gondola numbering across both rows with first section 5, used sections skipped, vertical orientation, cooler without address, no code writes no category, footprint too large, count·rows above 60, length and depth bounds, code patterns (`0510`, `12345`, `abc` rejected; `1`, `9999` accepted), section above 999, centre placement rounding and shift into the grid, determinism (same input, same output except ids), all results pass `validateLayout` without errors for a layout that also has an entrance.
- [x] 2.4 Implement `admin-ui/src/editor/shelfTemplates.ts` (`SHELF_TEMPLATES`, `buildShelfRow`), reusing `newElementIds`, `shelfMetadata`, `shelfMetadataChanges`. Add a comment that the default sizes are editor defaults, not measurements.
- [x] 2.5 Run `cd admin-ui && npm test`.

## 3. Editor UI

- [x] 3.1 `admin-ui/src/editor/LayoutEditor.tsx`: derive `selectedIds`, `selected` (only when exactly one), `selectionCount` from `editor`; render selection highlight for every selected element; show resize and rotate handles only for a single non-locked selection.
- [x] 3.2 Pointer: modifier click toggles (canvas and layer list), `moveMany` gesture with preview offset from `clampGroupDelta` (also fed into `coverageElements`), `marquee` gesture with a visible dashed rectangle (`LayoutEditor.css`), 4 px click threshold, modifier extends selection. Keep `onBackgroundDown` behaviour for create, pan and space.
- [x] 3.3 Keyboard in the existing `keyDown` handler: Ctrl/Cmd+A, Ctrl/Cmd+C, Ctrl/Cmd+V, Ctrl/Cmd+D (two or more selected: copy plus paste; one selected: unchanged `duplicate`), arrows and Delete act on the group (one confirmation text from design.md), Escape clears. Keep the early return for inputs and buttons.
- [x] 3.4 Clipboard ref `{ elements, pastes }`; messages of design.md (`Zwischenablage ist leer.`, skipped beacons, locked untouched, limit). Buttons `Kopieren` and `Einfügen` in the left column.
- [x] 3.5 Create `admin-ui/src/editor/TemplatePanel.tsx` ("Regalreihen": template select, count, length, depth, orientation, category code, first section, `Einfügen`) with labelled inputs, `aria-describedby` for the error message (`role="status"`), insertion at the canvas centre via `screenToWorld`, dispatch `createMany` with `select: true`. Mount it in the left column below the size presets ("Vorlagen").
- [x] 3.6 Multi-selection panel in the right column (count, six align buttons with the accessible names of design.md, `Kopieren`, `Duplizieren`, `Löschen`, `Auswahl aufheben`); disable align below two elements. Single-element inspector unchanged.
- [x] 3.7 `npm run typecheck`, `npm run lint`, `npm test`, `npm run build`.

## 4. Browser tests

- [x] 4.1 Create `admin-ui/tests/browser/editor-multiselect.spec.ts` in the style of `editor-keyboard-matrix.spec.ts` (mocked `/api/stores/store-1/layout/**`, fixture `src/editor/fixtures/store-layout.json`): modifier selection, marquee, group arrow move and undo, align left, copy/paste with shelf addresses, Ctrl+D on two elements, group delete with confirmation dialog, template insertion (wall shelf, gondola) and undo, invalid template input message, save draft body contains no `selectedIds`, `clipboard`, `template` keys and all ids are positive safe integers, legacy mode paste.
- [x] 4.2 Same file: keyboard-only path (Tab to the canvas, Ctrl+A, arrow move, Ctrl+C, Ctrl+V) and an axe check of the editor with a multi-selection and the template panel (use the helper pattern of `editor-accessibility.spec.ts`).
- [x] 4.3 Same file: smoke test with a generated layout of 500 shelves, select all, move by arrow, paste; the test fails only on a functional error, the elapsed time is printed into the log (no budget promised).
- [ ] 4.4 Run `cd admin-ui && npx playwright install chromium` if needed, then `npx playwright test tests/browser/editor-multiselect.spec.ts --project=functional` and the existing editor specs: `npx playwright test tests/browser/editor --project=functional` (pattern runs every `editor*.spec.ts`). Existing visual baselines must not change; if a baseline of the editor changes, stop and fix the cause instead of updating baselines. _Status 2026-12-06: functional part green in CI on 80f68bf9 (PR #370: 424 passed); visual: the editor screenshots were already red on eng/integration before this change, so "baseline unchanged" cannot be shown in the cloud -> stays open with 6.7 (Mensch: Baselines prüfen)._

## 5. Documentation

- [x] 5.1 Add a short German section "Mehrfachauswahl und Regalreihen" to `docs/pilot-readiness/operations/MARKT_EINRICHTEN.md` (shortcuts, template parameters, note that default sizes are editor defaults and that copies need product assignment again). Check the file exists first with `ls docs/pilot-readiness/operations/`; if the name differs, use the file that describes layout drawing.
- [x] 5.2 Update the keyboard hint text `le-keyboard-help` in `LayoutEditor.tsx` with the new shortcuts.

## 6. Final verification

- [x] 6.1 `cd admin-ui && npm test && npm run typecheck && npm run lint && npm run build && npm run check:bundle` (bundle budget unchanged or the PR explains the delta).
- [x] 6.2 `cd admin-ui && npm run test:browser` (functional and a11y projects) passes.
- [x] 6.3 From the repository root: `npx -y @fission-ai/openspec@1.3.1 validate add-editor-bulk-editing-and-templates --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.
- [x] 6.4 Verify `git diff --stat` touches only `admin-ui/`, `docs/pilot-readiness/operations/`, `openspec/changes/add-editor-bulk-editing-and-templates/` and `docs/engineering/backlog.yaml`/`CHANGE-BACKLOG.md` status lines; no backend, contract or generated files.
- [ ] 6.5 (Mensch: Betreiber des Pilotmarkts) Draw one aisle of the real store with the templates and report whether default sizes and numbering fit; adjust defaults in `shelfTemplates.ts` only with that result.
- [x] 6.6 Set `status` in `docs/engineering/backlog.yaml` for EP-23 and open the PR against `eng/integration` with the test output pasted. _Status set in the merge bookkeeping commit (PR #370)._
- [ ] 6.7 (Mensch: Baselines prüfen) Visual project in the cloud sandbox: 49 of 51 screenshot tests differ (all pages, not only the editor; 11 were already red on eng/integration). Not verified against a clean baseline here; baselines are not regenerated (D-10). Check on the team machine.
