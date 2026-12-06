## 0. Preconditions

- [ ] 0.1 Create branch `eng/add-editor-undo-redo-and-autosave` from `eng/integration`. Check `git log --oneline -- admin-ui/src/editor/LayoutEditor.tsx admin-ui/src/editor/model.ts admin-ui/src/EditorRoute.tsx` and open PRs of EP-12, EP-13, EP-20, EP-23, EP-24 for conflicts; rebase before the UI group.
- [ ] 0.2 Baseline: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run typecheck && npm run lint` pass; record the test counts.
- [ ] 0.3 Confirm the facts of the proposal: `grep -n "export function undo\|export function redo\|MAX_HISTORY\|export function replaceDocument\|export function documentSignature\|export function parseImportedDocument" admin-ui/src/editor/model.ts`; `grep -n "Rückgängig\|Wiederholen" admin-ui/src/editor/LayoutEditor.tsx`; `grep -rn "localStorage" admin-ui/src` lists only `ThemeControl.tsx`. If EP-23 changed `EditorState`, adapt names but keep the draft record document-only.

## 1. Pure module (tests first)

- [ ] 1.1 Create `admin-ui/src/editor/localDraft.test.ts` (picked up by the `src/editor/*.test.ts` glob of `npm test`) with a fake in-memory `DraftStorage`: failing tests for `draftKey`, `writeDraft`/`readDraft` round trip, `clearDraft`, expiry at 30 days (29 days kept, 31 removed), invalid JSON, unknown `format`, document failing `parseImportedDocument` (grid 0), size above 2,000,000 characters returns `too-large` and writes nothing, storage that throws on every method returns `unavailable` without throwing, `null` storage, `pruneDrafts` removes only prefixed expired or unparsable records and keeps foreign keys.
- [ ] 1.2 Implement `admin-ui/src/editor/localDraft.ts` as specified in design.md (data shapes). Obtain storage through a `localDraftStorage()` helper with try/catch around `globalThis.localStorage` (pattern of `sessionStorageOrNull` in `admin-ui/src/productStore.ts`).
- [ ] 1.3 `cd admin-ui && npm test` passes.

## 2. Hook and banner

- [ ] 2.1 Write failing tests in `admin-ui/src/editor/localDraft.test.ts` for the pure decision function `decideDraftOffer(record, initialDocument, now)` exported from `localDraft.ts`: returns `none`, `identical` (record to be removed), `offer` and `offer` with `baseChanged: true` exactly as in design.md decision 5.
- [ ] 2.2 Implement `decideDraftOffer` and `admin-ui/src/editor/useLocalDraft.ts`: inputs `scope`, `editorState`, `initialDocument`; outputs `{ pending, status, restore(state), discard(), clearNow() }`. Behaviour: mount read plus prune; debounce 1500 ms; write on `pagehide` and `visibilitychange` hidden; remove when not dirty; no write or remove while `pending`; status values `idle | saved(time) | unavailable | too-large`. Use `window.setTimeout` and clean up on unmount; no timers when `scope` is undefined.
- [ ] 2.3 Create `admin-ui/src/editor/DraftRestoreBanner.tsx` (German texts of design.md, `role="status"`, two real buttons, formatted time via `toLocaleString("de-AT")`).
- [ ] 2.4 `cd admin-ui && npm test && npm run typecheck && npm run lint`.

## 3. Wire into the editor

- [ ] 3.1 `admin-ui/src/editor/LayoutEditor.tsx`: add optional prop `draftScope?: string` to `LayoutEditorProps`; call `useLocalDraft`; render `DraftRestoreBanner` above `le-body`; on restore use `setEditor((current) => replaceDocument(current, record.document))` (existing import); render the status span next to `le-save-indicator` with `aria-live="polite"`; in the "Zurück" handler call `clearNow()` after the confirm. Keep the edit small.
- [ ] 3.2 `admin-ui/src/editor/LayoutEditor.css`: styles for the banner and status span using existing tokens (check dark theme and the `le-message` look).
- [ ] 3.3 `admin-ui/src/EditorRoute.tsx`: pass `draftScope={`store:${storeId}`}`. `admin-ui/src/LegacyEditorRoute.tsx`: pass `draftScope="legacy"`.
- [ ] 3.4 `cd admin-ui && npm run typecheck && npm run lint && npm test && npm run build`.

## 4. Browser tests

- [ ] 4.1 Create `admin-ui/tests/browser/editor-autosave.spec.ts` in the style of `editor-keyboard-matrix.spec.ts` (mocked `/api/stores/store-1/layout/**`, fixture `admin-ui/src/editor/fixtures/store-layout.json`, `fulfillCreatedVersion` from `./support/created`). Cases: record written after a move and a 2 s wait (use `page.clock` or `expect.poll`); reload shows the notice, "Wiederherstellen" restores, header shows unsaved state, no POST to `/versions`, "Rückgängig" returns to the saved position; "Verwerfen" removes the record; save removes the record; undo to saved state removes it; edit while notice pending keeps the stored record; expired and corrupt record seeded with `page.addInitScript` show no notice; blocked storage (`addInitScript` redefines `localStorage` getter to throw) keeps editing and saving working and shows "Lokale Sicherung nicht verfügbar"; "Zurück" with confirm removes the record.
- [ ] 4.2 Add an axe check of the notice (`@axe-core/playwright` `AxeBuilder`, as in `tests/browser/a11y.spec.ts`; `editor-accessibility.spec.ts` has no axe helper; the `a11y` project runs `a11y.spec.ts`, so put the check there or tag the new spec accordingly); keyboard operation of both buttons.
- [ ] 4.3 `cd admin-ui && npx playwright test --project=functional tests/browser/editor-autosave.spec.ts` and then `npm run test:browser`; update visual baselines only through the documented workflow if the header screenshot changes.

## 5. Verification

- [ ] 5.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run test:browser`.
- [ ] 5.2 `npx -y @fission-ai/openspec@1.3.1 validate add-editor-undo-redo-and-autosave --strict` and `validate --all --strict`.
- [ ] 5.3 (Mensch) Operator check on a real browser profile: edit, kill the tab, reopen, restore; confirm the wording of the notice and answer open question 1 of design.md (shared computers).
- [ ] 5.4 Tick completed checkboxes, write the status note (open questions answered) and push on branch `eng/add-editor-undo-redo-and-autosave`.
