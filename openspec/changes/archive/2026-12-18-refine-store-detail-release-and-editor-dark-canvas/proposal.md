## Why

The Impeccable review of the admin density change left three findings open: on a store with many beacons the store detail columns differ by 100 % in height (rendered finding `first-viewport-column-overflow`), "Für Kunden freigeben" is the primary action even while the readiness check reports blocking findings, and the plan sheet of the layout editor stays white in the dark theme.

## What Changes

- Store detail: more than seven beacons collapse to the first five with an in-place "Alle N Beacons anzeigen" toggle; layout versions move into the side column. No information is removed.
- Release button: while the readiness check of the store has blocking findings, "Für Kunden freigeben" is a warning button (not primary) with an inline warning that names the count and links to Pilot-Bereitschaft, and the confirmation names the blockers. The release stays enabled. With no blocking findings it stays primary.
- Editor canvas: new web-only design tokens with dark values (sheet, sheet border, grid line, element outline, issue stroke, overlay colours); the canvas, grid, outlines, selection and overlays use them. Element labels use white or dark ink, whichever reaches 4.5:1 on the element fill.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: store detail balance and release warning.
- `ui-quality`: the editor canvas follows the colour theme.

## Impact

- `admin-ui/src` (`StoreDetailPage.tsx`, `StoreSetupSection.tsx`, `storeRelease.ts`, `editor/`), `design-tokens/tokens.json` and generated outputs, Linux visual baselines (store detail, editor).
- API, routes, roles and business rules: unchanged. The release still does not depend on the readiness verdict.
- Not in this change: replacing `window.confirm` with a dialog, copy review, sidebar structure.
