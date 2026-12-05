## Why

Store operators draw and number shelves individually. The layout editor has a single selection, a single-element duplicate command and three whole-store size presets. Audit evidence is in `docs/engineering/audit/03-backend-and-digitalization.md` §5, §6.1 hotspot 1 and §10 item 7. The relevant code is `admin-ui/src/editor/LayoutEditor.tsx` (`TEMPLATES`, `onElementDown`, `applyTemplate`) and `admin-ui/src/editor/model.ts` (`selectedId`, `applyCommand`).

## What Changes

- Select multiple elements on the canvas or in the layer list, and move them together by pointer or keyboard.
- Copy, paste and duplicate supported fixtures in the current editor, with one undo step per mutation and fresh shelf addresses for copies.
- Insert a numbered shelf row from a module template using EP-13's repetition geometry and the existing shelf address format.
- Offer an optional 0.5 m editor snap step alongside the 1 m default.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-layout-management` gains multi-selection, batch movement and copying, numbered templates and configurable editor snapping.

## Impact

- Admin UI only. Main integration points are `admin-ui/src/editor/LayoutEditor.tsx`, `LayoutEditor.css`, `model.ts` and `metadata.ts` in the same directory. EP-13 supplies `floorplanRepeat.ts`. Work includes focused Node and Playwright coverage.
- Hard dependencies are `define-spatial-store-model` (EP-02) for coordinate semantics and `add-floorplan-vector-import` (EP-13) for the pure repeat helper. Soft dependencies are empty.
- Lane `layout`. Serialize changes to `LayoutEditor.tsx` with EP-12, EP-13, EP-14, EP-16 and EP-24. Coordinate reducer edits in `model.ts` and additive deltas for `store-layout-management`. Keep EP-13's import application through `createMany`.
- Cloud class 1. No API, persistence migration or new dependency. Existing store drafts keep their layout shape, and legacy/global editor behavior stays as before.
- EP-13 owns calibrated plan import, arbitrary line tracing, proposal review and import provenance. EP-23 owns the parameterized manual template and numbering of new shelves. Group deletion, group rotation and resizing, rectangle selection, shared or saved template libraries, cross-editor clipboard, aisle objects and automatic label conventions are out of scope.
