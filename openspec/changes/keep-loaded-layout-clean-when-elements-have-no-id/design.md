## Context

`createEditorState(document)` is the only entry that builds editor state from a loaded document (`LayoutEditor.tsx`
line 118); `replaceDocument` reuses its `.document` for imports. State: `document`, history, `savedSignature`. Dirty
= `documentSignature(document) !== savedSignature`. Drafts (EP-54): `useLocalDraft` writes while dirty, with
`baseSignature = savedSignature`; `decideDraftOffer` compares the draft document and `baseSignature` with the loaded
document's signature.

## Goals / Non-Goals

Goals: load of an id-less document is clean; same input gives the same state (ids included); ids still reach the
server on the first save; publish cannot be attempted with unpersisted ids.
Non-goals: server-side migration; touching ids that exist; the repair flow for invalid ids; changing autosave timing.

## Decisions

1. **Deterministic ids, assigned at load.** `assignMissingIds(document)`: `used` = `String(id)` of all elements with
   an id; `next` = largest `isMobileElementId` id + 1 (1 when none); for each element without id (`undefined` or
   `null`) in array order take `next`, increment while `used` has it, add to `used`. Result is a safe positive integer
   as long as the largest id is below 2^53 - elements count; if `next` would exceed `Number.MAX_SAFE_INTEGER` fall
   back to `freshNumericId` for that element (practically unreachable, kept so the function never throws).
   Alternative: hash of the element content: rejected, two identical elements need distinct ids and an edit would
   change the id. Alternative: keep random ids and store them in the draft: rejected, the load is still different
   on every visit and the base signature never matches.
2. **`savedSignature` from the id-assigned copy.** Alternative "mark the document dirty on purpose" (current): rejected
   by the queue evidence (prompt on every close, banner on every visit).
3. **`idsPending` flag outside the signature.** Needed because the stored layout still lacks ids and the backend
   rejects publishing it (`validateMobileElementIds`). Without the flag the clean editor would enable "Veröffentlichen"
   and the server would answer 400 with a message the operator cannot act on (the save button would be disabled).
   Flag set in `createEditorState` when at least one id was assigned; `markSaved` sets it false; undo/redo/replace
   keep it (the saved server copy still lacks the ids until a save). Alternative: let publish call save first:
   rejected, larger behaviour change in `LayoutEditor`.
4. **Draft stability.** The draft stores the id-assigned document and `baseSignature` of the assigned copy. The next
   load of the same stored document yields the same ids, so `decideDraftOffer` reports `baseChanged: false`; an
   untouched session writes no draft at all.
5. **Save button and guards.** Enabled when `dirty || idsPending || allowUnchangedSave`, in both the button
   (`aria-disabled`) and the `saveDocument` guard; `publish()` guard and publish `disabled` also test `idsPending`.
   The header status keeps "Gespeichert" semantics driven by `dirty`; the hint line carries the id message.
6. **Hint placement and accessibility (EP-55/EP-82).** One `<p id="le-ids-hint" role="status">` next to the publish
   button, only when `!readOnly && saveMode === "draft" && idsPending`; the publish button gets
   `aria-describedby` with `le-ids-hint` (joined with `le-import-hint` when both show). Plain text, no colour-only
   meaning, same class as `le-import-hint`. Immediate mode (legacy global editor) has no separate publish action:
   no hint, save enabled.
7. **History and viewers.** `createEditorState` returns `past: []`, so the assignment is not an undo step; undo
   never reaches a state without ids (the oldest history entry is the assigned load). In read-only mode (EP-85) the
   save and publish buttons and the hint are not rendered, `LocalDraftController` is not mounted (no draft), the
   status shows "Nur Lesen"; `dirty` is false so `beforeunload` stays quiet.

## Data shapes

`EditorState` adds `idsPending: boolean`. No persisted format changes (drafts keep `format`, `document`,
`baseSignature`).

## Error cases

Duplicate existing ids are untouched (validation reports them as today). An id of `0`, negative, fractional or a
string is "present" for this function (not assigned); `repairMobileElementIds` still handles it.

## Risks

A draft written by an older build holds random ids; the next load offers it with `baseChanged: true`, as for any
changed base. One-time, harmless. The existing test line 111 asserted the old rule and is rewritten, not deleted.

## Migration

None.

## Open questions for the team

1. Should the backend stop accepting id-less drafts (then the editor assignment is the only path)? Not decided here.
2. Should the editor save the assigned ids automatically on first load for roles that may edit? Not decided here
   (it would create a version without an operator action).
