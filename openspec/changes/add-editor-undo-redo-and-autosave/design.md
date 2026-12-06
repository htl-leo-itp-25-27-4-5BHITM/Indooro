## Context

`LayoutEditor.tsx` owns `EditorState` (`model.ts`): `{ document, past, future, savedSignature, selectedId }`.
`isDirty(state)` compares `documentSignature(document)` (JSON without `exportDate`) with `savedSignature`.
`markSaved` is called after `onSaveDraft`/`onSaveCurrent` resolve. `replaceDocument(state, doc)` swaps the document
as one undoable step and keeps `savedSignature`, which is exactly the semantics of "restored but not saved".
`parseImportedDocument` validates an unknown document (grid 1..1000, 5000 elements, finite coordinates, unique ids).
The component is mounted by `EditorRoute.tsx` (`key={storeId}`, store mode) and `LegacyEditorRoute.tsx` (key
`versionId ?? "current"`, legacy mode, saves are immediate and public). Browser storage is used elsewhere only
defensively (`productStore.ts`: try/catch, injected storage).

Undo/redo exists (see proposal). This change adds persistence of the dirty document only.

## Goals / Non-Goals

Goals: after a reload, crash or accidental tab close, the operator is offered the last unsaved state of the layout;
restoring is explicit, undoable and never silent; a failure of the browser storage never breaks editing; no data
leaves the browser.

Non-Goals: persisting `past`/`future`; server autosave; resolving conflicts with newer server versions (EP-20);
syncing between tabs or devices; encrypting the record; any change to the layout JSON format.

## Decisions

1. **Local only, in `localStorage`.** Alternatives: (a) server autosave through `POST .../versions`: rejected,
   each autosave would create a version and flood the history that EP-20 turns into a restore list, and it needs
   the roles/store scope rules per tick. (b) `sessionStorage`: rejected, it is lost when the tab is closed, the
   main case. (c) IndexedDB: rejected for now, layouts are small (5000 elements are about 1-2 MB of JSON) and the
   synchronous API is easier to flush on `pagehide`; revisit if the size cap bites (open question 2).
2. **One slot per scope, last writer wins.** Key `indooro.admin.editor.draft.v1:<scope>`, scope `store:<storeId>`
   or `legacy`. Not per layout version: after "Entwurf speichern" the route replaces the URL with the new
   `layoutId` and a reload must still find the edits made after that save.
3. **Record** (JSON string):
   `{ "format": "indooro-editor-draft/1", "savedAt": "<ISO-8601 UTC>", "baseSignature": "<documentSignature of the document the editor was loaded with>", "document": LayoutDocument }`.
   Unknown `format`, invalid JSON or a `document` that fails `parseImportedDocument` is treated as absent and the
   record is removed.
4. **When it is written.** The hook watches the document. If `isDirty` is false: remove the record (this covers
   save, undo back to the saved state). If dirty: write after 1500 ms without further change (debounce), and write
   immediately on `pagehide` and on `visibilitychange` to `hidden`. Gesture previews are not documents, so a drag
   writes once at `pointerup`. While a restore offer is pending, nothing is written or removed, so the stored
   record is not overwritten before the operator decides.
5. **When it is offered.** On mount, `readDraft(scope)`:
   - none, expired (older than 30 days) or invalid: nothing;
   - `documentSignature(record.document) === documentSignature(initialDocument)`: nothing, record removed (it holds
     no unsaved change);
   - otherwise show `DraftRestoreBanner` (`role="status"`, not modal): "Nicht gespeicherte Änderungen vom
     {Datum, Uhrzeit} gefunden." with buttons "Wiederherstellen" and "Verwerfen". If `baseSignature` differs from
     the signature of `initialDocument`, add: "Die gespeicherte Version hat sich seitdem geändert. Beim Speichern
     wird der Stand der Sicherung gespeichert." (no merge, see EP-20).
   "Wiederherstellen" calls `replaceDocument(state, record.document)` (one undo step, dirty). "Verwerfen" removes
   the record. Both hide the banner and end the pending state.
6. **Discard on purpose.** The existing confirm in "Zurück" (`Ungespeicherte Änderungen verwerfen?`) removes the
   record when confirmed. Import and "Neues Layout" keep the record logic unchanged (they are undoable edits).
7. **Limits and failure.** Serialized record above 2,000,000 characters: not written, status text "Lokale
   Sicherung zu groß". `getItem`/`setItem`/`removeItem` throwing (private window, blocked storage, quota): caught,
   status text "Lokale Sicherung nicht verfügbar", editing continues, the `beforeunload` prompt stays. On mount,
   `pruneDrafts` removes records under the prefix whose `savedAt` is older than 30 days or unparsable.
8. **Privacy.** The record contains only the layout document (shop name, geometry, shelf codes, beacon codes), no
   user name, token or personal data. It stays in the browser profile of the operator. On a shared computer it
   remains until saved, discarded or expired; open question 1.
9. **Status text.** Next to the existing save indicator: "Lokal gesichert 14:32" (time of the last successful
   write), shown only while dirty. Announced politely (`aria-live="polite"` on a small span), not on every write
   more often than the debounce.

## Data shapes

```ts
export const DRAFT_FORMAT = "indooro-editor-draft/1";
export interface LocalDraftRecord { format: typeof DRAFT_FORMAT; savedAt: string; baseSignature: string; document: LayoutDocument; }
export type DraftStorage = Pick<Storage, "getItem" | "setItem" | "removeItem" | "key" | "length">;
export function draftKey(scope: string): string;            // "indooro.admin.editor.draft.v1:" + scope
export function readDraft(storage: DraftStorage | null, scope: string, now: Date): { record: LocalDraftRecord } | { record: null; reason: "none" | "expired" | "invalid" | "unavailable" };
export function writeDraft(storage: DraftStorage | null, scope: string, record: LocalDraftRecord): "ok" | "too-large" | "unavailable";
export function clearDraft(storage: DraftStorage | null, scope: string): void;
export function pruneDrafts(storage: DraftStorage | null, now: Date): number;
```

`storage` is `globalThis.localStorage` obtained inside try/catch (the accessor itself can throw), `null` when
unavailable.

## Error cases

Storage missing or throwing: see decision 7. Corrupt JSON: record removed, no banner. Record for a different store:
cannot happen, the scope contains the store id. Restore of a document with element ids that violate the editor
rules (for example old non-numeric ids): `replaceDocument` accepts them like an import; the existing validation
panel and "Element-IDs reparieren" flow handle them. Two tabs editing the same store: both write the same slot,
the later write wins; the banner of the next load shows that state.

## Risks

- `LayoutEditor.tsx` is a hot file; the edit is limited to one prop, one hook call, one banner, one status span and
  one line in the "Zurück" handler.
- A stale local record could overwrite newer server work if restored blindly: mitigated by the explicit choice,
  the `baseSignature` warning and by the fact that restore only fills the editor, nothing is sent until the
  operator presses "Entwurf speichern" (EP-20 adds the real conflict check).
- Debounced writes of a 1-2 MB document: one `JSON.stringify` per 1.5 s of idle time only while dirty; acceptable.
  Measure in the Playwright test with a 5000 element layout (no budget claimed here).

## Migration

None. No record exists before the first release; the format is versioned in its key and its `format` field.

## Open questions for the team

1. Shared computers: should the record be tied to the signed-in admin (key with the subject of `/api/admin/me`) and
   removed on logout? Logout is a plain link (`/admin/logout`, `main.tsx`), so removal on logout needs a hook there.
2. Is `localStorage` with a 2,000,000 character cap enough for the largest real layout, or is IndexedDB needed?
3. Should the restore offer also be shown when only `exportDate` differs? (Current answer: no, it is metadata.)
