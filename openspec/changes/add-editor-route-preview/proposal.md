## Why

Operators need to see the floor cells a shopper can traverse and the path to a particular shelf. Audit `docs/engineering/audit/03-backend-and-digitalization.md` §6.1 hotspot 2 identifies the invisible walkable area, and §10 item 7 calls for an entrance-to-shelf preview. The current `admin-ui/src/editor/LayoutEditor.tsx` renders the draft and beacon coverage, and `admin-ui/src/editor/MobileCurrentPreview.tsx` displays the current mobile layout. EP-12 adds the draft reachability findings that this change builds on.

## What Changes

- Add an optional walkable-floor and route layer to the store editor reachability UI.
- From the single entrance, show a deterministic shortest cell path to the selected shelf's canonical access cell.
- Show a clear German status for a missing route or unavailable analysis and invalidate the overlay when its inputs change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `store-layout-management` gains a read-only route preview for the open store draft.

## Impact

- Admin UI only. Extend `admin-ui/src/editor/LayoutEditor.tsx`, `LayoutEditor.css` and EP-12's `reachability.ts`, `reachability.worker.ts`, `useReachability.ts` and `ReachabilityPanel.tsx` in the same directory. Add route logic and tests beside those files, plus a Playwright spec.
- Hard dependency is `add-layout-reachability-validation` (EP-12), which brings in `define-spatial-store-model` (EP-02). Soft dependencies are empty.
- Lane `layout`. Serialize editor integration with EP-12, EP-13, EP-14, EP-16 and EP-23. EP-12 owns the shared analyzer, findings and existing deep links. EP-13 owns pre-acceptance plan proposals. Its accepted geometry becomes ordinary input to the preview once applied to the draft.
- Cloud class 1. No API, migration or new dependency. Preview state is local and read-only.
- Out of scope are changes to readiness, validation and release rules, proposal preview and import classification, legacy/global editor mode, mobile route parity claims, live positioning, routing profiles, multi-entrance selection and multi-stop routing.
