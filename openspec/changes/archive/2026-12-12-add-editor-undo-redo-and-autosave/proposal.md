## Why

The idea of this row was "undo/redo stack and local draft autosave in the editor". Verified against the code, only
the second half is missing.

- **Undo and redo already exist and are tested.** `admin-ui/src/editor/model.ts` keeps `past` and `future` in
  `EditorState` (80 steps, `MAX_HISTORY`), `undo`, `redo`, `replaceDocument` (import is one undoable step). Every
  `applyCommand` is one step; a pointer gesture (move, resize, rotate) dispatches exactly one command on
  `pointerup` (`LayoutEditor.tsx`, `onPointerUp`). `LayoutEditor.tsx` has the buttons "Rückgängig" and
  "Wiederholen" (canvas toolbar, disabled when the stack is empty) and the shortcuts Ctrl/Cmd+Z, Shift+Ctrl/Cmd+Z,
  Ctrl/Cmd+Y. Tests: `admin-ui/src/editor/editor.test.ts`, `anchor-editor.test.ts`, `planImport.test.ts`, and
  Playwright `editor-accessibility.spec.ts` ("named history controls and global undo/redo shortcuts"),
  `editor-canvas-edge-cases.spec.ts`. Nothing is written for undo/redo. Group steps for multi-selection are owned
  by EP-23 (`add-editor-bulk-editing-and-templates`, requirement that every group operation is one history step).
- **Unsaved work is lost on a crash, a closed tab or a reload.** The editor state lives only in React state
  (`useState(() => createEditorState(initialDocument))`). The only protection is a `beforeunload` prompt and a
  confirm on "Zurück". `grep -rn "localStorage" admin-ui/src` finds only the theme (`ThemeControl.tsx`);
  `productStore.ts` uses `sessionStorage` for the selected store. "Entwurf speichern" is a server version
  (`POST /api/stores/{storeId}/layout/versions`, `activate: false`) that the operator must press by hand.

So undo/redo is dropped from this change (covered) and the change narrows to **local draft autosave**: the
unsaved document is kept in the browser and offered for restore after a reload or crash.

The change ID keeps "undo-redo" because backlog IDs are final (CHANGE-BACKLOG.md); the name is accepted as is and
this note records that undo/redo is out of scope and nothing is built for it.

## What Changes

- New pure module `admin-ui/src/editor/localDraft.ts`: record format `indooro-editor-draft/1`, key per scope
  (`indooro.admin.editor.draft.v1:store:<storeId>` or `...:legacy`), `readDraft`, `writeDraft`, `clearDraft`,
  `pruneDrafts`, with an injected `Pick<Storage, ...>` (pattern of `productStore.ts`) so tests need no browser.
  Every storage access is wrapped in try/catch; a size cap and a 30 day expiry apply.
- New hook `admin-ui/src/editor/useLocalDraft.ts` and component `DraftRestoreBanner.tsx`: debounced write
  (1.5 s) of the current document while it is dirty, immediate write on `pagehide` and when the tab becomes
  hidden, removal of the record when the document equals the server-saved one (after save, after undoing back to
  the saved state, after explicit discard).
- `LayoutEditor.tsx` (small edit): new optional prop `draftScope` (no prop, no autosave), hook call, banner above
  the canvas, a quiet status text next to the existing save indicator ("Lokal gesichert 14:32"), and clearing the
  record when the operator confirms "Ungespeicherte Änderungen verwerfen?" in "Zurück".
- `EditorRoute.tsx` and `LegacyEditorRoute.tsx` pass `draftScope` (`store:<storeId>` / `legacy`).
- Restore goes through `replaceDocument`, so it is one undoable step, leaves `savedSignature` untouched (the editor
  shows "Ungespeicherte Änderungen") and never calls the API.
- Unit tests (`localDraft.test.ts`) and a Playwright spec `editor-autosave.spec.ts`.

## Capabilities

- `store-layout-management` (existing, `openspec/specs/store-layout-management/spec.md`): ADDED requirements for
  local draft autosave, restore offer, and failure behaviour. No existing requirement text is changed.

## Impact

- Files: new `admin-ui/src/editor/localDraft.ts`, `useLocalDraft.ts`, `DraftRestoreBanner.tsx`,
  `localDraft.test.ts`, `admin-ui/tests/browser/editor-autosave.spec.ts`; edits in `LayoutEditor.tsx`,
  `LayoutEditor.css` (banner), `EditorRoute.tsx`, `LegacyEditorRoute.tsx`. About 450-650 changed lines.
- API, database, OpenAPI, Swift, backend: no change. No migration. No new dependency.
- Dependencies by EP id: none hard. Soft EP-23 (adds `selectedIds` to `EditorState`; the draft stores only the
  `LayoutDocument`, so the shapes do not touch), soft EP-20 (conflict handling on the server save; a local draft
  that is older than the server version is only flagged here, see design), soft EP-52 (draft and published
  separation on the server is a different "draft"; wording in this change says "lokale Sicherung").
- Shared files that can conflict: `LayoutEditor.tsx`, `LayoutEditor.css`, `EditorRoute.tsx` (EP-12, EP-13, EP-14,
  EP-16, EP-19, EP-20, EP-23, EP-24, EP-53). Mitigation: logic in new files, small local edits, lane `editor`. Note: lane `editor` is defined as `admin-ui/src/editor/**`; the two one-line `draftScope` prop edits in
  `admin-ui/src/EditorRoute.tsx` and `LegacyEditorRoute.tsx` lie just outside it and must not be run in parallel with
  another change editing those files (EP-20, EP-53).
- Cloud class 1 (node:test and Playwright with mocked API, Linux).
- NOT in this change: undo/redo (exists), persisting the undo history across reloads, server-side autosave or
  automatic server versions (would flood the version history), cross-device or cross-user draft sharing,
  conflict resolution against a newer server version (EP-20), multi-tab merging, drafts of non-layout admin pages.
