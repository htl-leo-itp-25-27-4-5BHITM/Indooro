## 1. Baseline

- [x] 1.1 Start the local stack with a realistic seed; capture all admin pages at 1440 x 900 and 1920 x 1080 and run the measurements of design D6. Keep captures out of git except the few pairs used for the review.
- [x] 1.2 Install Impeccable for the project (hooks off), write `PRODUCT.md` and `DESIGN.md`, run `critique` and `audit`; list accepted and rejected findings in the pull request.
- [x] 1.3 Correct D2 to D4 where the running application contradicts them.

## 2. Shared patterns

- [x] 2.1 Page header, filter bar, row actions and shell spacing.

## 3. Stores

- [x] 3.1 Store list and dashboard.
- [x] 3.2 Store detail workspace.
- [x] 3.3 Readiness with findings in the first view.

## 4. Catalogue and beacons

- [x] 4.1 Products table and import on request.
- [x] 4.2 Beacon table and assignment bar on selection.
- [x] 4.3 Implement `hide-write-controls-for-store-viewer-on-beacons-and-products-pages` and tick its tasks.

## 5. Editor

- [x] 5.1 One header line, larger canvas, panels scroll inside. Measured at DEMO-DICHT: canvas 369744 to 486434 px² at 1440x900, 888137 to 994136 at 1920x1080; header: route header 36 px, note row and editor header 101 px (wrapped) to one 49 px row; document height equals viewport (900, 1080) before and after; side panels and the secondary area scroll inside.

## 6. Proof

- [x] 6.1 Unit, browser, accessibility and bundle checks pass; Linux baselines regenerated once and reviewed.
- [x] 6.2 Repeat the measurements on the same seed; report each target as met or missed, with before and after pairs. Result: `measurements/RESULT.md` (store detail and products met, readiness not measurable as defined, first view met, CSV workflow back at 3 clicks after the one-click chooser fix: met).
- [x] 6.3 Walk through the five workflows against the real backend, with `admin` and `store-viewer`. Result 2026-12-18: the admin walk is the measured run in `measurements/RESULT.md`. The `store-viewer` (local account `indooro-viewer`, scope DEMO-MITTE) walked all five workflows on the real backend and local Keycloak, light theme, 1440 x 900, UI of this branch through the dev proxy: blocking product (store detail, readiness with 2 blocking findings, "Produkt suchen" opens the products page with the store and the product preselected, the row is visible), free beacon (5 beacon rows, no assign control), correct product (12 rows, no edit, delete or availability control), CSV import (no import button, no file input), store to editor (editor opens with the notice "Nur Lesen", no save or publish control). Write attempts with the viewer session returned 403 for product create, product bulk, beacon create, layout version save and both import-session creates; audit log, import session, beacon, assignment and layout counts and the store timestamp were unchanged afterwards. Destructive endpoints were deliberately not fired on the shared stack. Two defects found and fixed in the same walk: the readiness link "Produkt suchen" did not carry the store, and it was hidden for every role except admin. Screenshots in `/private/tmp/admin-open-items/` (`6.3-viewer-*.png`).
  - 2026-12-16: walked with `admin` (light and dark) and `store-manager` against the local backend; all five workflows reachable. Not done with `store-viewer`: the local realm has no viewer account; viewer behaviour is covered only by mocked browser specs.
