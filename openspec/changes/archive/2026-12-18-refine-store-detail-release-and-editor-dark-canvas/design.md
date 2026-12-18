## Context

Findings come from `measurements/IMPECCABLE.md` of the archived change `2026-12-16-restructure-admin-workspace-density` (rendered scan, store `DEMO-DICHT`: main column 163 % of the viewport, side column 63 %; critique items 15 and 19).

## Decisions

### D1 Column balance without hiding information

The main column keeps set-up status, beacons and change history; the side column takes customer release, layout versions, master data and archiving. The beacon table lists the first five rows when a store has more than seven beacons (a collapse that hides one or two rows is not worth a control) and expands in place; the toggle is a button with `aria-expanded`, the assign flow and the row actions are unchanged. Measured on the 15-beacon seed: page height 1646 px to 1089 px, columns within 10 % of each other.

### D2 Release stays possible, the weight follows the readiness state

The specification forbids making the release depend on readiness, so the button is never disabled. The setup checklist already loads the readiness report; it hands the report to the page (no second request). Blocking findings (and a checked layout) turn the button into a secondary warning button, add an inline warning with the count and a link, and extend the confirmation text with the count and the first three blocking messages. A failed or missing readiness call leaves the button primary (unknown is not a blocker).

### D3 Canvas tokens

Seven themed tokens (`editor-sheet`, `editor-sheet-border`, `editor-grid-line`, `editor-element-outline`, `editor-issue-stroke`, `editor-overlay-danger`, `editor-overlay-warning`) and two constant ink tokens (`editor-label-on-dark-fill`, `editor-label-on-light-fill`). The selection stroke reuses `editor-handle-stroke`. The element type fills stay the same in both themes: on the dark sheet each fill is at least 3.5:1 (the QR anchor, which is nearly the sheet colour, is carried by its outline at 4.9:1). Label ink is chosen per fill (white or `#0b1a21`), because white failed 4.5:1 on six default fills in the light theme already.

### D4 Out of scope

Export and print (anchor print page, JSON export) are unchanged and stay light. The customer-view preview inside the editor keeps its light sheet because it shows what the customer app draws.
