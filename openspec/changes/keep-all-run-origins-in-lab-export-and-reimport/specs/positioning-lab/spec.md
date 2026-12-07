## ADDED Requirements

### Requirement: Campaign bundle round trip keeps every run origin

The campaign bundle (`campaignBundle` / `parseCampaignBundle`) SHALL accept for each run the origin `real`, `synthetic`, `simulated`, `external` and `unknown`, and SHALL return the run with the same origin it was exported with. A run whose `origin` is missing or is not one of these five values SHALL still make the bundle invalid with the error code `bundle-run`. The bundle format and its `schemaVersion` SHALL NOT change.

#### Scenario: Every origin survives export and re-load

- **GIVEN** a campaign with one run per origin `real`, `synthetic`, `simulated`, `external` and `unknown`
- **WHEN** `parseCampaignBundle(JSON.stringify(campaignBundle(campaign, runs)))` is called
- **THEN** a bundle is returned without errors and each run has the origin it had before the export

#### Scenario: Missing or foreign origin is still rejected

- **GIVEN** a bundle whose run has no `origin`, or `"origin": "measured"`
- **WHEN** it is parsed
- **THEN** no bundle is returned and the issue `bundle-run` says the origin is missing or invalid

### Requirement: CSV and JSON import restore every exported run origin and never turn it into a measurement

For CSV and JSON rows (column or field `origin`, as written by `samplesToCsv`) and for the JSON root field `origin` the import SHALL map the values `real` (also `echt`, `echtdaten`, `measured`, `gemessen`), `synthetic` (`synthetisch`), `simulated` (`simuliert`), `external` (`extern`) and `unknown` (`unbekannt`), compared without case and surrounding blanks, to a suggested origin of the same name. A non-empty value outside this set SHALL count as `unknown` and add the warning `origin-column-unrecognised`. A file with several distinct resulting values (rows, or JSON root and rows) SHALL take the least-measured of them in the order `unknown`, `synthetic`, `simulated`, `external`, `real` and SHALL add the warning `mixed-origin-column`; a JSON root origin SHALL never make rows with a less-measured origin look more measured. Whenever the resulting suggestion is not `real` the import SHALL add a warning (`synthetic-origin-column` for `synthetic`, `origin-column-not-measured` for `simulated`, `external` and `unknown`). Empty cells SHALL be ignored.

#### Scenario: Exported samples CSV of each origin re-imports with the same origin

- **GIVEN** `samplesToCsv(run)` for a run of each of the five origins
- **WHEN** it is imported with `runImport`
- **THEN** `suggested.origin` equals the run's origin, and for `simulated`, `external` and `unknown` the warning `origin-column-not-measured` is present

#### Scenario: Long-format CSV with reference columns keeps its origin

- **GIVEN** a long-format CSV with the columns `refX` and `refY` whose `origin` cells all say `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated`, never `real`

#### Scenario: Mixed file takes the least-measured origin

- **GIVEN** a CSV whose `origin` cells hold `real` and `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated` and the warning `mixed-origin-column` is present

#### Scenario: Unrecognised value is not guessed

- **GIVEN** a CSV whose `origin` cells hold `banana`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `unknown` and the warning `origin-column-unrecognised` is present

#### Scenario: JSON root origin

- **GIVEN** a JSON file with `"origin": "external"`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `external` and the warning `origin-column-not-measured` is present

#### Scenario: JSON root and row origins disagree

- **GIVEN** a JSON file with root `"origin": "real"` whose rows say `simulated`
- **WHEN** it is imported
- **THEN** `suggested.origin` is `simulated` and the warning `mixed-origin-column` is present

### Requirement: Import wizard never presets measured data without a statement

The import wizard SHALL preselect the origin the file states (all five values, including from a recording's session line). When the file states no origin, the wizard SHALL preselect `unknown` ("HERKUNFT UNBEKANNT, keine Messung"), or `synthetic` when the file name starts with `synthetic` or `synthetisch`, and SHALL NOT preselect `real`. A choice made by the user SHALL NOT be overridden by a later suggestion from the file. A run is stored as `real` only when the file says `real` or the user selects it.

#### Scenario: Re-imported simulated CSV is not labelled measured

- **GIVEN** the CSV produced by `samplesToCsv` for a `simulated` run
- **WHEN** it is dropped into the wizard and checked
- **THEN** the origin select shows `simulated` and the stored run has origin `simulated`

#### Scenario: File without origin declaration

- **GIVEN** a CSV without an `origin` column and a file name `feld-lauf.csv`
- **WHEN** it is dropped into the wizard
- **THEN** the origin select shows `unknown`; after the user selects `real` and accepts, the stored run has origin `real`

#### Scenario: User choice wins

- **GIVEN** a CSV whose column says `simulated` and a user who changed the select to `real` before checking
- **WHEN** the check runs
- **THEN** the select still shows `real`
