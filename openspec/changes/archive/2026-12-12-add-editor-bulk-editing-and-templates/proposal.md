## Why

Store operators build a layout from many shelf sections, and the layout editor handles them one at a time. Evidence (code state of `eng/integration`):

- `admin-ui/src/editor/model.ts`: `EditorState.selectedId` holds one id; `selectElement` replaces it. Commands `move`, `delete`, `duplicate` take a single `id`. `duplicate` copies one element at +1/+1 and keeps the shelf's `category` (`CODE/SECTION`) and `meter`.
- `admin-ui/src/editor/LayoutEditor.tsx`: `onElementDown` starts a move gesture for one element, arrow keys and Delete act on `editorRef.current.selectedId`, Ctrl+D duplicates one element, there is no copy or paste, no alignment, and the library creates one 4 × 2 m element per click or drag. The "Vorlagen" buttons (`TEMPLATES`) only set the whole store size and clear the layout.
- A shelf row of 8 sections therefore costs 8 drags, 8 category entries and 8 section numbers, and a copied shelf immediately raises the editor error `shelf-address-duplicate` (`validation.ts`). The backend rejects the same state on publish (`LayoutDocumentValidator.validatePublishedShelfRouting`: "bereits einem anderen Regal zugeordnet").
- Audit `docs/engineering/audit/03-backend-and-digitalization.md` section 5 (table row "Missing": multi-select, group move, clipboard, align/distribute, element library of typical shelf modules; rows "Templates" and "Copy/paste") and the onboarding walk in section 6, where drawing the layout is the largest manual step.

## What Changes

- Multi-selection in the editor: Shift/Ctrl/Cmd+click on canvas and in the layer list toggles, rubber-band drag on empty canvas (select tool) selects, Ctrl/Cmd+A selects all, Escape clears.
- Group operations, each one undo step: move by pointer and by arrow keys (keeping relative positions, clamped to the grid), align left/centre/right/top/middle/bottom, delete (one confirmation), copy, paste and duplicate.
- Copies get new element ids, fresh `A<n>` QR anchor ids, no beacon identity, no product bindings (`layoutCode`, `productPositions`) and a free shelf address (`CODE/SECTION` with the next unused section of the same code), so a paste never creates `shelf-address-duplicate`.
- Shelf row templates "Gondel" (two back-to-back rows), "Wandregal" and "Kühlregal": a dialog with module count, module length, depth, orientation, optional category code and first section inserts the modules as one undoable step at the centre of the view, selected as a group.
- A pure module `shelfTemplates.ts` (geometry and numbering) and `selection.ts` (selection, align, copy preparation) with unit tests; the reducer in `model.ts` gets the new commands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-layout-management`: ADDED requirements for multi-selection, group operations, copies that keep addresses unique, and shelf row templates. No existing requirement text changes, so no MODIFIED block is needed.

## Impact

- Files (admin-ui only): `admin-ui/src/editor/model.ts` (state field, commands), new `selection.ts`, `shelfTemplates.ts`, `TemplatePanel.tsx`, edits in `LayoutEditor.tsx` and `LayoutEditor.css`, new tests `selection.test.ts`, `shelfTemplates.test.ts`, additions to `editor.test.ts`, new `admin-ui/tests/browser/editor-multiselect.spec.ts`. About 700 changed lines.
- API, contract, backend, migrations, dependencies: none. The persisted layout JSON keeps its shape (no new keys, `locked`, `category`, `meter` as today). Legacy/global mode behaves the same, including numbering of legacy beacons.
- Lane `editor` (defined in `docs/engineering/backlog.yaml`, `admin-ui/src/editor/**`; shared with EP-24). Shared files that can conflict: `LayoutEditor.tsx` and `model.ts` with EP-12 (in progress, reachability overlay), EP-13 (plan import panel, repeat tool), EP-14, EP-19, EP-20, EP-24, EP-54. Soft dependencies EP-12 and EP-13: whichever merges later rebases; this change adds its code in new files and keeps edits in `LayoutEditor.tsx` local to the selection, key handling and left panel.
- Boundary to EP-13 (`add-floorplan-vector-import`): EP-13 owns "repeat shelf along a line on a calibrated underlay" (`floorplanRepeat.ts`, decision 9) and import review. This change owns manual, parameterised insertion at a point. The two do not share code; unify later only if both prove to need one geometry function.
- Boundary to EP-54 (undo/redo and autosave): undo, redo and the 80-step history exist (`model.ts`); this change only makes every group operation one history step. Persistent drafts are EP-54.
- Cloud class 1 (Node unit tests and Playwright on Linux).
- Not in this change: group resize or rotate, distribute, snap to other elements, a user-saved template library, system clipboard or cross-store copy, aisle objects, automatic shelf labels, a 0.5 m snap step, changing the existing single-element `duplicate` command, changing the `accessAngle` default of 90 (TD-9), backend validation.
