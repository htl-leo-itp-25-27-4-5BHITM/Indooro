## 0. Preconditions

- [ ] 0.1 Create branch `eng/add-read-only-editor-mode-for-viewers` from `eng/integration`. Baseline: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run typecheck && npm run lint && npm run build && npm run check:bundle`; write the printed `initialJS`, `totalJS`, `css`, `chunkJS` numbers into the PR description as "before".
- [ ] 0.2 EP-112 (`lazy-load-store-only-editor-panels`, lane `editor`) must be merged first (lane rule: one writing change at a time). Then `git log --oneline -- admin-ui/src/editor/LayoutEditor.tsx admin-ui/src/EditorRoute.tsx admin-ui/src/main.tsx` and open PRs of lane `editor` and `admin-ui`; rebase before group 2. Re-read the sidebar JSX: after EP-112 `UnderlayPanel`, `RepeatLinePanel`, `PlanImportBlock` and the floorplan host are `lazy`; the read-only gate wraps them with `{!readOnly && ...}` so they are never requested.
- [ ] 0.3 Confirm the facts: `grep -n "export function canWrite\|export function isStoreScoped" admin-ui/src/routes.ts`; `grep -n "EditorRoute api\|LegacyEditorRoute api" admin-ui/src/main.tsx`; `grep -n "export function undo\|export function redo\|export function replaceDocument\|export function applyCommand" admin-ui/src/editor/model.ts`; `grep -n "setEditor\|startGesture\|api\.\(put\|post\|delete\)" admin-ui/src/editor/LayoutEditor.tsx admin-ui/src/editor/UnderlayPanel.tsx` and list every writer in a PR comment; `ls admin-ui/src/editor/fixtures/store-layout.json`. If a writer other than the ones in design D2 and D3 exists, add it to the gate list.

## 1. Pure module (tests first)

- [ ] 1.1 Create `admin-ui/src/editor/readOnly.test.ts` (picked up by the `src/editor/*.test.ts` glob of `npm test`) with failing tests: `isEditorReadOnly` is false for `admin`, `region-manager`, `store-manager`, `store-editor` and true for `store-viewer`, `null`, `undefined`, `""`, `"unknown"`; `guardReadOnly(true, s, selectElement(s, 2))` returns the selection change; `guardReadOnly(true, s, X)` returns `s` for X from each of `applyCommand(s, {type: "move", ...})`, `applyCommand(s, {type: "delete", ...})`, `undo`, `redo` (on a state with history), `replaceDocument(s, other)` using `admin-ui/src/editor/fixtures/store-layout.json`; `guardReadOnly(false, s, X)` returns X; `READ_ONLY_REASON` starts with "Nur Lesen".
- [ ] 1.2 Create `admin-ui/src/editor/readOnly.ts` as in design D2 (`READ_ONLY_REASON`, `isEditorReadOnly(role)` using `canWrite` from `../routes`, `guardReadOnly`). No React import.
- [ ] 1.3 `cd admin-ui && npm test` passes.

## 2. Editor and routes

- [ ] 2.1 `admin-ui/src/editor/LayoutEditor.tsx`: add `readOnly?: boolean` (default false) to `LayoutEditorProps`; `readOnlyRef`; wrap `setEditor` with `guardReadOnly` as in design D2 (stable `useCallback`, empty dependencies). Do not change any other behaviour when `readOnly` is false.
- [ ] 2.2 Same file, sources (design D3): `onElementDown` and `onBackgroundDown` start only selection, marquee, pan and route-preview picking in read-only mode; `keyDown` early branch; reset `tool` to `select`; no resize or rotate handles; header, sidebar and inspector gates as listed in the proposal; do not mount `LocalDraftController` when read-only; do not render `UnderlayPanel`. Inspector shows a `<dl>` of the selected element's values.
- [ ] 2.3 Same file and `admin-ui/src/editor/LayoutEditor.css`: banner `<p className="le-readonly" role="status">` with `READ_ONLY_REASON`, short indicator "Nur Lesen" instead of `le-save-indicator`, `aria-describedby` on the canvas, read-only keyboard help text. Existing colour tokens only.
- [ ] 2.4 `admin-ui/src/EditorRoute.tsx`: required prop `role: string`; `const readOnly = isEditorReadOnly(role)`; pass `readOnly`, and no `onSaveDraft`/`onPublish`/`draftScope` when read-only; hide the note field and the "Als Entwurf wiederherstellen" button when read-only. `admin-ui/src/main.tsx`: `<EditorRoute api={api} role={user.role} />`. `LegacyEditorRoute.tsx` unchanged.
- [ ] 2.5 `cd admin-ui && npm test && npm run typecheck && npm run lint` pass.

## 3. Browser tests

- [ ] 3.1 Create `admin-ui/tests/browser/editor-read-only.spec.ts` in the style of `editor-roles.spec.ts` (mocked `/api/admin/me` with `role: "store-viewer"`, scope store-1, mocked `/api/stores/store-1/layout/**`, fixture `admin-ui/src/editor/fixtures/store-layout.json`). Cases of the spec scenarios: banner and absent controls; drag, Delete, arrows, Ctrl+Z, Ctrl+D leave the exported JSON equal to the loaded layout and show no dirty indicator and no dialog; inspect, zoom, export, route preview work; every recorded request is a `GET`; no localStorage key with the draft prefix (`grep -n "PREFIX\|draftKey" admin-ui/src/editor/localDraft.ts` for the prefix); unknown role `"intern"` is read-only; version list shows no restore button and no note field.
- [ ] 3.2 Same spec: regression guard with a `store-editor` profile (save and publish controls present, a save sends the POST) and a `store-manager` profile (no banner).
- [ ] 3.3 Same spec or `tests/browser/a11y.spec.ts`: axe check of the read-only editor (`withTags(["wcag2a","wcag2aa","wcag21a","wcag21aa"])`), light and dark theme as the existing editor a11y specs do; keyboard-only path to the canvas reads the banner.
- [ ] 3.4 `cd admin-ui && npx playwright test --project=functional tests/browser/editor-read-only.spec.ts` then `npm run test:browser`. If an existing visual baseline changes: stop, add `(Mensch: Baselines prüfen)` to the PR, do not update snapshots.

## 4. Verification

- [ ] 4.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run test:browser`.
- [ ] 4.2 `cd admin-ui && npm run check:bundle`: `initialJS` unchanged at or below 300000 raw and 100000 gzip (decision D-14, never raised); no lazy chunk above 150000 raw; write before and after numbers into the PR. A budget failure is a `blocked` report, not a budget change.
- [ ] 4.3 `npx -y @fission-ai/openspec@1.3.1 validate add-read-only-editor-mode-for-viewers --strict` and `validate --all --strict`.
- [ ] 4.4 (Mensch: Rollen prüfen) With a real Keycloak user of role `store-viewer` on a test stack: open the editor of the assigned store, confirm the wording of the banner (design open question 1), and that a forced `POST` is still answered 403.
- [ ] 4.5 Tick completed checkboxes, write the status note (open questions answered) and push on branch `eng/add-read-only-editor-mode-for-viewers`.
