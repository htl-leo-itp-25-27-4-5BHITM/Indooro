## Context

`DataOrigin` has five values. Export writes all five (bundle JSON field `origin`, CSV column `origin`). Three readers narrow it: `parseCampaignBundle` (`export.ts:103`), `MetaCollector.add` (`import.ts:420-423`, CSV) and the JSON reader (`import.ts:712`). The wizard's `guessOrigin(fileName, suggested?)` returns `suggested`, else `unknown` for `.jsonl`, else `synthetic` for a `synthetic*` file name, else `real`. The `.jsonl` branch shows the intended rule ("origin is never guessed"); the CSV branch is a leftover from before `unknown` existed. The CLI (`headless.ts:92-100`, `docs/CLI.md:35`) already resolves: file suggestion, file name `synthetic*`, else `unknown`.

## Goals / Non-Goals

Goals: every origin the Lab can write can be read back unchanged; no import path turns a stated non-measured origin into `real`; an undeclared file is never silently labelled measured.
Non-goals: new origin values, per-row origins, changing recording-format origin resolution, changing export formats (no new columns, no schema bump: the bundle `schemaVersion` stays, the accepted set only grows).

## Decisions

D1. One constant. `DATA_ORIGINS` moves from `src/cli/origins.ts` to `src/core/origin.ts` (next to the exhaustive `ORIGIN_PRESENTATION`); `cli/origins.ts` re-exports it so CLI imports stay valid. Add `isDataOrigin(v: unknown): v is DataOrigin`. Alternative: `Object.keys(ORIGIN_PRESENTATION)`; rejected because the explicit tuple with `satisfies readonly DataOrigin[]` gives a compile error for a missing value and a stable order.

D2. Bundle: replace the two-value test by `!isDataOrigin(r.origin)`. Same code `bundle-run`, same message. Unknown strings and a missing field remain errors, so a hand-edited bundle with `"origin":"measured"` is still rejected (the stored value is `real`).

D3. CSV/JSON origin cell parsing: `parseOriginCell(raw): DataOrigin | "unrecognised" | undefined` in `import.ts` (trim, lower-case; empty gives `undefined` and is ignored as today). Aliases: `real`, `echt`, `echtdaten`, `measured`, `gemessen` to `real`; `synthetic`, `synthetisch`; `simulated`, `simuliert`; `external`, `extern`; `unknown`, `unbekannt`. `unrecognised` is counted as `unknown`.

D4. Mixed file. All distinct values are collected. Result = first present of `unknown`, `synthetic`, `simulated`, `external`, `real`. Rationale: the run must not look more measured than any of its rows; `unknown` is least trustworthy, `external` is a third-party measurement and the closest to `real`. Alternative: reject mixed files; rejected because today a mixed synthetic/real file imports with a warning and the existing behaviour is kept. Warning `mixed-origin-column` (count of distinct values) is added when more than one distinct value occurs.

D5. Warnings (`DataIssue`, severity `warning`): `synthetic-origin-column` unchanged text; `origin-column-not-measured` for resulting `simulated`, `external`, `unknown` ("Die Spalte „origin“ kennzeichnet … als <LABEL>; Die Messreihe muss mit dieser Herkunft übernommen werden"); `origin-column-unrecognised` with up to 3 example values. Label text comes from `ORIGIN_PRESENTATION`.

D6. JSON root `origin` uses the same `parseOriginCell` and the same resolution and warning function as the rows (`MetaCollector`): the root value is added to the set of row origins instead of overwriting the suggestion (today line 712 overwrites it), so root `real` over rows `simulated` gives `simulated` plus `mixed-origin-column`; unrecognised gives `unknown` plus `origin-column-unrecognised`; a root origin other than `real` adds `origin-column-not-measured` (or `synthetic-origin-column`) as for CSV.

D7. Wizard default. `guessOrigin(fileName, suggested?)`: `suggested` wins; `.jsonl` gives `unknown`; file name `synthetic*` gives `synthetic`; otherwise `unknown` (was `real`). The select initial state in `ImportWizard.tsx:37` becomes `unknown`. The user can still pick `real`; a file whose `origin` column says `real` preselects `real`. Evidence this is allowed: no requirement in `add-positioning-lab`, `extend-positioning-lab-for-benchmarks` or `extend-recording-format-provenance` prescribes `real` as import default (grep over `openspec/` for default/origin/ImportWizard); the Lab spec says origin is carried and never guessed (`recording-format` "Every reader ... without an explicit origin SHALL resolve to `unknown`"), the CLI default is `unknown`, and the UI already has the "HERKUNFT UNBEKANNT, keine Messung" presentation. Alternative: keep `real` for legacy CSV and rely on the column; rejected because a hand-made CSV is exactly the case where the Lab cannot know. Cost: one extra click for field CSVs; the hint text of the select is updated to say so.

D8. `check()` in the wizard keeps `originTouched`: a file suggestion never overrides a user choice.

## Checked, no change needed

Reproduced 2026-12-07 in a scratch copy: `referencesToCsv` is not an import format (`runImport` gives `missing-column`), so the re-import path of EP-166 is `samplesToCsv` only. The headless CLI takes `outcome.suggested.origin` as source `file` (`headless.ts:92`): a CSV/JSON with a non-measured origin column now resolves to that origin instead of `unknown`, never toward `real`; `docs/CLI.md:35` gets one sentence. Field workflow: `HUMAN-TODO.md` 7.2 and `scripts/field/*` import recordings (`.jsonl`, origin from the session line, `guessOrigin` returns `unknown` for them), not CSV, so nothing there relies on the `real` default; samples under `tools/beacon-lab/samples` used by tests are `.jsonl` or carry an explicit root `origin`.

## Data shapes

No format change. `ImportOutcome.suggested.origin` already has type `DataOrigin`; it now carries all five values.

## Error cases

- Bundle run with `origin` absent, `null`, `"measured"`, `"x"`: error `bundle-run` (unchanged message).
- CSV `origin` column with all cells empty: no suggestion, wizard default `unknown`.
- CSV with `origin` `banana`: suggestion `unknown`, warning `origin-column-unrecognised`.

## Risks

- Behaviour change of the wizard default (see D7): the Lab's own e2e and unit tests that import CSV without a column must be checked. `e2e/import.spec.ts` lines 27/59 and `screenshots.spec.ts:42` select the origin explicitly; `e2e/continuous-truth.spec.ts:15` and `import.spec.ts:88` take it from a recording. Unit tests `DataPage.test.tsx:39,58` pin `real` and are changed in task 1.
- A report that counts runs as measured evidence (`report/reportModel.ts:235`, `isMeasuredEvidence`) already treats non-`real` runs correctly; no change.

## Open questions for the team

1. Should a CSV without any origin declaration really preselect `unknown`, or `real` as before (D7)? The plan implements `unknown`; reverting is one line in `guessOrigin`, one in `ImportWizard.tsx`, and two test expectations.
2. Is the mixed-file order in D4 right (`external` closer to `real` than `simulated`; `unknown` first even though `synthetic` is a stronger statement, because a row of undeclared origin may be anything and the file must not look better than it can be shown to be)?
