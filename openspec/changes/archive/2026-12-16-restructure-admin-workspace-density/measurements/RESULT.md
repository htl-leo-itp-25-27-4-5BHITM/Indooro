# Result of the density measurement (task 6.2)

Same seed (store `DEMO-DICHT`, 20 products per page of 40+, 15 beacons), same script `scripts/dev/measure_admin_density.py`, same stack, Chromium 1255. Before: `baseline.json` (commit `40bc2b0a`). After: `after.json` (branch `sprint3/b5-proof`, integration at `5300e188` plus cleanup). Pairs: `before/*.jpg` and `after/*.jpg` (1440 x 900, light, first view). `h` = document height in px, `first` = top of the first data row / first finding / first open set-up step (store detail), `rows` = rows fully visible in the first view. The after-run had no errors; dark and light heights are equal on every page.

## Pages at 1440 x 900

| Page | h before | h after | first before | first after | rows before | rows after |
|---|---|---|---|---|---|---|
| Store detail | 14422 | 1624 | 1322 | 196 | 0 | 17 |
| Products | 3728 | 1727 | 886 | 309 | 0 | 9 |
| Readiness | 1608 | 900 (viewport floor), content ends at 700 | 908 | 169 | 0 | 7 (all 7 findings) |
| Beacons | 2650 | 1825 | 528 | 269 | 5 | 12 |
| Stores | 900 | 900 | 529 | 237 | 4 | 4 |
| Dashboard | 1194 | 900 | 423 | 169 | 4 | 10 |

At 1920 x 1080: store detail 14422 to 1624 (first 1322 to 196), products 2936 to 1679 (886 to 309), readiness 1608 to 1080 (908 to 169, all 7 findings visible), beacons 2650 to 1825 (528 to 269), dashboard 1194 to 1080 (423 to 169). Details in `after.json`.

Editor (canvas = `.le-canvas`): 1440 x 900: 369744 to 486434 px²; 1920 x 1080: 888137 to 994136 px². The page height stays at the viewport (900, 1080) before and after; side panels and the secondary area scroll inside.

## Workflows (clicks / scroll in px)

| Workflow | 1440 before | 1440 after | 1920 before | 1920 after |
|---|---|---|---|---|
| Find a blocking product and open it | 3 / 76 | 3 / 0 | 3 / 0 | 3 / 0 |
| Assign a free beacon (not executed) | 3 / 1482 | 3 / 0 | 3 / 1302 | 3 / 0 |
| Correct a product (not executed) | 4 / 1414 | 4 / 35 | 4 / 725 | 4 / 0 |
| Start a CSV import (not executed) | 3 / 0 | 3 / 0 | 3 / 0 | 3 / 0 |
| Store to editor | 1 / 1590 | 1 / 271 | 1 / 1410 | 1 / 91 |

The CSV workflow is: store select (2), "CSV-Import" in the products header opens the panel and the file chooser (1). Since PR 640 this took a second click on the file input; the header button opens the chooser again, so the path is back at 3 clicks. With the panel open the header button reopens the chooser, and the panel has its own "Schließen" button (closing keeps a staged file and comparison). Measured on the shared backend with `scripts/dev/measure_admin_density.py`; the script no longer counts the file-input click.

## Targets of D6

| Target | Verdict |
|---|---|
| Store detail at most half the former height at 1440, equal rows | Met for height: 1624 of 14422 px (11 %). Caveat on "equal rows": the old page listed the whole change history (about 190 entries in the baseline data); the new page shows the five newest and a link to the full "Änderungsprotokoll". Beacons (15), layout versions and set-up steps are unchanged. The script's row count is not comparable (216 detail-list items before, other selector now). |
| Products at most half the former height at 1440, equal rows | Met: 1727 of 3728 px (46 %); 20 rows per page both times. At 1920 the ratio is 57 % (target is defined for 1440 only). |
| Readiness at most half the former height at 1440, equal rows | Not measurable as defined, not changed: half of 1608 is 804 px, which is below the 900 px viewport, and a page cannot be measured shorter than the viewport. The page is exactly the viewport height (900); its content ends at 700 px, i.e. 44 % of the old height and below 804. All 7 findings are still listed. |
| First finding or first data row visible without scrolling | Met: store detail 196, products 309 (9 rows visible), readiness 169 (all 7 findings visible); beacons 269, stores 237, dashboard 169. Before: none of the three was visible at 1440. |
| No workflow needs more clicks than before | Met: all five workflows have equal click counts at both sizes ("start a CSV import" is back at 3 after the one-click chooser fix). Scroll distance fell in every workflow where it was above 0. Only "store to editor" still needs a scroll (271 px at 1440, 91 px at 1920): the "Layout Editor öffnen" link sits in the layout section below the first view. |

Not measured here: usability with the real `store-viewer` role (task 6.3, orchestrator).
