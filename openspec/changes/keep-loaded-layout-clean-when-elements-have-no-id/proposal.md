## Why

Loading a layout whose elements have no `id` leaves the editor "dirty" at once, and the local draft never matches
the next visit. Reproduced 2026-12-07 on `origin/eng/integration` (scratch copy of `model.ts`, `tsx --test`):

```ts
const d = { shopName: "S", gridSize: { width: 20, height: 20 }, elements: [{ type: "shelf", x: 1, y: 1, width: 2, height: 1 }] };
isDirty(createEditorState(d));                                   // true, expected false
createEditorState(d).document.elements[0].id === createEditorState(d).document.elements[0].id; // false
```

Evidence in `admin-ui/src/editor/model.ts`:

- `createEditorState` (lines 98-106) copies the document, gives every element without `id` a random 53-bit id
  (`freshNumericId`, `crypto.getRandomValues`), but computes `savedSignature` from the original `document`
  argument (line 105). `isDirty` (line 144) compares the id-assigned `state.document` with that signature, so it is
  `true` right after load.
- `LayoutEditor.tsx` line 118 calls `createEditorState(initialDocument)`; `dirty` (line 175) drives the header text
  "Ungespeicherte Änderungen", the enabled save button (line 686), the disabled publish button (line 687) and the
  `beforeunload` prompt (lines 332-333). A viewer who only looks at a layout is warned when closing the tab.
- `useLocalDraft.ts` (lines 33-42) writes a draft 1.5 s after load because the editor is dirty. The draft holds the
  random ids of this visit. The next visit assigns new random ids, so `decideDraftOffer` (`localDraft.ts` line 95)
  sees a different document and offers "Wiederherstellen" every time, with nothing the operator changed.
- The existing test `editor.test.ts` line 111 pins the behaviour: "assigning an ID to an old document needs a save".
  The intent was right (the id must reach the server), the mechanism (dirty on load, random ids) is the bug.

Where id-less elements come from (verified): the backend accepts them on purpose.
`LayoutDocumentValidator.validateId` (line 169-172) returns for a missing id with the comment "Older layout
documents can omit element ids"; `validateMobileElementIds` (lines 25-40) rejects a missing id only when a layout is
published, because the iOS decoder needs an Int64 `id` (`api/openapi/indooro-mobile.yaml` `LayoutElement.id`,
integer, minimum 1; EP-106 `ignore-layout-elements-without-coordinates` keeps `id` required in Swift). So id-less
elements are stored drafts and legacy layout documents written before ids were enforced, and hand-made or imported
JSON. `parseImportedDocument` and `repairMobileElementIds` already treat the same population.

## What Changes

- `createEditorState` assigns missing ids deterministically (document order, starting after the largest positive
  integer id, skipping every id already used) instead of randomly, and computes `savedSignature` from the
  id-assigned copy. Loading is clean and the same document always gives the same ids, so a draft written in one
  visit has the ids of the next visit.
- The save is still needed once to persist the ids (publish requires them). `EditorState` gets a boolean
  `idsPending`: true when `createEditorState` assigned ids, cleared by `markSaved`. It is not part of the document
  signature, so it does not make the editor dirty, does not write a draft and does not trigger `beforeunload`.
  `LayoutEditor` keeps the save button enabled and the publish button disabled while `idsPending` (editable roles, draft mode; viewers (EP-85) and the legacy immediate editor show no hint), with one hint line
  "Fehlende Element-IDs wurden ergänzt. Bitte speichern, bevor Sie veröffentlichen."
- The test at `editor.test.ts` line 111 is changed to the new rule; new tests first (see `tasks.md`).
- `freshNumericId`/`newElementId` (random ids for elements created in the editor and for `repairMobileElementIds`)
  stay as they are.

## Capabilities

- Modified: `store-layout-management` (two ADDED requirements; the same capability holds the EP-54, EP-52 and EP-85 editor requirements, so no other capability fits). The EP-54 requirements about unsaved changes and
  draft restore (`add-editor-undo-redo-and-autosave`, merged, human tasks open, not archived) are not in
  `openspec/specs/`, so they cannot be MODIFIED here; the new requirements state the rule for id-less documents
  and refer to them. When EP-54 is archived, nothing in them contradicts this change.

## Impact

- Files (lane `editor`): `admin-ui/src/editor/model.ts` (`createEditorState`, `EditorState`, `markSaved`, one new
  helper), `admin-ui/src/editor/LayoutEditor.tsx` (three conditions and one hint line), tests
  `admin-ui/src/editor/editor.test.ts` (changed test, new tests), `admin-ui/src/editor/localDraft.test.ts` or a new
  `admin-ui/src/editor/idlessLoad.test.ts`, `admin-ui/tests/browser/editor-autosave.spec.ts` (one scenario). About
  100-200 changed lines, one short session.
- Shared files: `LayoutEditor.tsx` is shared with every editor change (lane `editor`: one writer at a time; EP-161
  edits the autosave spec file only). The edit is three small conditions, a conflict is local.
- API, contract, backend, Flyway, dependencies: none. Cloud class 1.
- Behaviour change: an id-less layout opens clean; the first save sends the assigned ids (wanted, publish needs
  them); drafts are stable across visits. Documents that already have ids behave exactly as before.
- Not in the change: backend acceptance of id-less drafts (kept, comment says older documents); migrating stored
  layouts server-side; changing id generation for new elements; the "iOS-IDs reparieren" flow for non-numeric ids.
