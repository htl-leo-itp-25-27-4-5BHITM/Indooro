## 0. Preconditions

- [ ] 0.1 Confirm EP-54 is merged: `ls admin-ui/src/editor/` lists `localDraft.ts`, `useLocalDraft.ts`, `LocalDraftController.tsx`. If not, stop.
- [ ] 0.2 Baseline: `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run lint && npm run typecheck` pass; note it in the PR.
- [ ] 0.3 Create branch `eng/keep-loaded-layout-clean-when-elements-have-no-id` from `eng/integration`; no other open change edits `LayoutEditor.tsx` (lane `editor`), else rebase on it first.

## 1. Tests first

- [ ] 1.1 `admin-ui/src/editor/editor.test.ts` (line ~111, test "old ids are normalized ..."): change `assert.equal(isDirty(state), true, "assigning an ID ...")` to `false` and assert `state.idsPending === true`; add `idsPending === false` for a document with ids. Expected to fail until 2.1.
- [ ] 1.2 New `admin-ui/src/editor/idlessLoad.test.ts` (flat file; the `npm test` glob is `src/editor/*.test.ts`): clean load; ids 8 and 9 after 7 in array order; `null` id treated as missing; two states from the same input are `deepEqual`; existing ids unchanged; string id `"9"` blocks 9; `markSaved` clears `idsPending`; undo back to load keeps `idsPending`; edit then `isDirty` true and `savedSignature` equals the signature of the assigned load; `decideDraftOffer(record of an edited session, createEditorState(sameInput).savedSignature)` returns `baseChanged: false`.
- [ ] 1.3 Add the Playwright scenarios (id-less mock layout) to `admin-ui/tests/browser/editor-autosave.spec.ts`: no draft and no notice after 3 s and reload; edited draft restored after reload without the "Version hat sich geändert" text; hint shown, publish disabled, save request carries ids. Run `cd admin-ui && npx playwright test tests/browser/editor-autosave.spec.ts --project=functional --trace off` (expected red until section 3).

## 2. Model

- [ ] 2.1 `admin-ui/src/editor/model.ts`: add `idsPending: boolean` to `EditorState`; add pure `assignMissingIds(document)` (design decision 1); `createEditorState` uses it and computes `savedSignature` from the assigned copy; `markSaved` sets `idsPending: false`. `replaceDocument`, `undo`, `redo` keep the field.
- [ ] 2.2 `cd admin-ui && node --import tsx --test src/editor/editor.test.ts src/editor/idlessLoad.test.ts` green; fix other tests that construct `EditorState` literals.

## 3. Editor UI

- [ ] 3.1 `admin-ui/src/editor/LayoutEditor.tsx`: save enabled when `dirty || editor.idsPending || allowUnchangedSave` (lines ~582 and ~686); publish disabled when `dirty || editor.idsPending` (line ~687); one hint line with the German text of the spec near `le-message`.
- [ ] 3.2 Playwright spec of 1.3 green.

## 4. Final verification

- [ ] 4.1 `cd admin-ui && npm test && npm run lint && npm run typecheck && npm run build && npm run check:bundle`.
- [ ] 4.2 `npx -y @fission-ai/openspec@1.3.1 validate keep-loaded-layout-clean-when-elements-have-no-id --strict` and `--all --strict`.
- [ ] 4.3 PR text states: ids are deterministic, publish needs the save, no backend change.
