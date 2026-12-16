## Context

Evidence: captures under `docs/engineering/abschluss-bilder/` (2026-12-07). They are the starting hypothesis. Task 1 measures the running application again before any change.

## Decisions

### D1 Direction

A quiet tool for daily work. Structure comes from alignment, dividers and spacing; a card is used only for something that is a separate object. Existing colours, tokens and typeface stay.

### D2 Page patterns

| Pattern | Pages | Rule |
|---|---|---|
| List | stores, products, beacons | header line, filter line, table; first data row in the upper third at 1440 x 900 |
| Workspace | store detail, readiness | main column for work, side column for state and facts; one column below 1100 px |
| Canvas | editor | one header line; panels scroll inside, the page does not |

Header line: title, count or state, actions. No eyebrow label above the title and no sentence that repeats the title. Help that explains a rule stays, next to the control it belongs to.

Baseline correction: where the eyebrow is the only place that names the store (readiness: the title is only "Pilot-Bereitschaft"), store name and code move into the header line. The editor also has a publication-note input on a line of its own; it moves next to the publish action, so the canvas pattern keeps one header line.

### D3 Row actions

One visible primary action and the existing `RowMenu` for the rest. Delete stays in the menu and keeps its confirmation.

### D4 Store detail

Main column: set-up steps that are still open (finished ones collapse to a count), beacons, layout versions. Side column: customer release, master data. Change history shows the last five entries with the existing link to the full log. Tabs are the fallback if two columns do not work with real data.

Baseline correction: the running page also has the change history (up to 200 entries with the seed) and "Store archivieren". The five history entries close the main column; archiving sits at the end of the side column. The master-data form has two columns today and becomes one column in the side column.

### D5 Impeccable

Use it to find and check problems, not as the source of the visual style. Install it for the project, review the files it adds and commit only what the project needs. Order: `init` and `document` for `PRODUCT.md` and `DESIGN.md`, `critique` and `audit` before the change, `layout` and `distill` while working, `detect` and `audit` after. Its hooks stay off, because they would run for every team member. A finding that conflicts with an approved token or an accessibility gate is rejected with a reason.

### D6 Measurement

A Playwright script runs on the same seed before and after, at 1440 x 900 and 1920 x 1080: page height, position of the first data row or first finding, visible rows. Five workflows are measured in clicks and scroll distance: find a blocking product and open it, assign a free beacon, correct a product, start a CSV import, go from a store to its editor. The seed needs enough rows to be realistic; use at least 40 products and 15 beacons.

Targets, set before implementation and not adjusted afterwards: store detail, products and readiness at most half their former height at 1440 px with equal rows; first finding visible without scrolling; no workflow needs more clicks than before. A missed target is reported as missed.

## Risks / Trade-offs

- An action in a menu is harder to discover. The most frequent one stays visible.
- Many browser tests address labels and roles. Keep accessible names; change a test only when the interaction changed on purpose.
- Baselines must come from the Linux workflow. Regenerate them once at the end.
- The editor has a strict bundle budget. Do not raise it.
