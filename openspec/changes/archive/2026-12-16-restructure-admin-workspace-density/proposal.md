## Why

The admin panel stacks almost everything in one column of full-width cards. Captures at 1440 px width show the effect: 12 products need 2610 px, the readiness verdict pushes its findings below the fold, and store detail is one column of seven sections. Staff scroll to compare things that belong together. Erik and the teacher named this as the main weakness.

## What Changes

- One compact page header, one single-line filter bar and one table row pattern with a primary action and an overflow menu, used by all list pages.
- Store detail becomes a workspace: tasks and state beside each other, history and rarely used data out of the main flow.
- Readiness shows the verdict and the list of findings in the first view.
- Products: import opens on request; rows are one or two lines high. Beacons: the assignment bar appears only with a selection.
- Editor: one header line with store, state and main actions; the canvas gets the freed height.
- Dashboard: work that needs attention first; links that repeat the navigation go away.
- Write controls on Beacons and Products follow the role (implements `hide-write-controls-for-store-viewer-on-beacons-and-products-pages`).
- `PRODUCT.md` and `DESIGN.md` at the repository root state the rules, so later work does not bring the stacked cards back.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `admin-platform-management`: density and first-view rules for work pages.

## Impact

- `admin-ui/src` pages, shared components, styles and tests; Linux visual baselines.
- API, routes, roles and business rules: unchanged.
- Not in this change: new features, a new component library, recipes, the legacy static admin, the mobile layout beyond keeping it working.
