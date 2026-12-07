## Context

`resultsToCsv(results, runs?)` writes one row per evaluation. Aisle columns are added when `results.some(r => r.aisle)`. EP-87 requires the origin and "Lab-Näherung" next to every aisle figure in every export. The CSV is the only export without the text.

## Goals / Non-goals

- Goal: a CSV row that has an aisle figure also says, in the same row, where the truth came from and that the figure is a Lab approximation.
- Goal: no change for CSVs without an aisle figure; no change to existing column positions.
- Non-goal: changing the metric, the JSON, the UI text, or any threshold.

## Decisions

1. **One extra column `aisle_label`, appended after the aisle columns.** Alternative: a `# ...` comment line above the header; rejected, RFC 4180 readers (spreadsheets, pandas default) read it as data or a broken header, and the file's contract says RFC 4180. Alternative: put the text into `origin_label`; rejected, that column exists only with `runs` and describes the data, not the figure. Alternative: put the whole `aisle.note`; rejected, it is two long sentences with a comma-free but verbose text; the spec asks for the label, not the note.
2. **Value `<origin label> · Lab-Näherung`.** The spec scenario names both words ("SIMULIERT" and "Lab-Näherung"). Origin label from `resultOriginLabel(r, runs)` with `runs`, else `originLabel(r.origin)`, so external data shows its dataset in the UI and the CLI still gets a plain label. The separator ` · ` (U+00B7) needs no CSV quoting; `csvCell` quotes anyway if a dataset name contains a comma. Fixed constant `AISLE_LAB_LABEL = "Lab-Näherung"` in `exports.ts`; no new import cycle (origin helpers are already imported).
3. **Empty cell for a result without `aisle`** in a mixed list, as for the numeric aisle columns.
4. **Per-row, not per-file.** A row can be split off a file; the label travels with the figure.

## Data shape

Header with aisle: `..., config_hash[, origin_label], aisle_correct_share, aisle_epochs, aisle_walking_correct_share, aisle_label`. Example row end: `..., 0.8,10,0.8,SIMULIERT · Lab-Näherung`.

## Error cases

`r.aisle` present but origin `unknown`: the label reads `HERKUNFT UNBEKANNT, keine Messung · Lab-Näherung` (contains a comma, so `csvCell` quotes it; asserted in a test).

## Risks

- A downstream script that assumed exactly 3 trailing aisle columns breaks; the grep found none (see proposal Impact), and the aisle columns are new in the unmerged-to-main EP-87.
- Tests that use `slice(-3)` or `endsWith(",,,")` (`aisle.test.ts`) must be updated in the same change.

## Migration

None. Files exported before this change are unchanged and simply lack the column.

## Open questions for the team

1. Should the label also be a separate `aisle_origin` column (machine readable) instead of one combined text? The combined text follows the spec wording; split is a later, additive change.
