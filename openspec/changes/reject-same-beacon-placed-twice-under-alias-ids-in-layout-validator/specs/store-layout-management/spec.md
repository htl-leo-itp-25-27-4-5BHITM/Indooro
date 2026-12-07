## ADDED Requirements

### Requirement: Layout validation rejects one beacon placed twice under alias identifiers
`LayoutDocumentValidator.validate` SHALL derive for every beacon element the effective beacon key that the publish-time assignment check uses (trimmed `beaconId`, else trimmed `beaconCode`, else trimmed `identityKey`, compared case-sensitively; an empty key is no key) and SHALL reject a layout in which a second beacon element has the same effective key as an earlier one with HTTP 400 and the message `elements[<index>].beaconId ist doppelt vorhanden.`. Every document that was rejected before SHALL keep its rejection message, and the shared parity fixture SHALL contain these cases with the same expectation on the backend side, registered under the existing divergence of the beacon rules while the generator copy does not mirror beacons.

#### Scenario: Trailing space does not make a second beacon
- **GIVEN** a layout with the beacons `{beaconId:"B1"}` and `{beaconId:"B1 "}`
- **WHEN** `validate` runs
- **THEN** it throws a 400 whose message ends with `.beaconId ist doppelt vorhanden.` and names `elements[1]`

#### Scenario: beaconCode is the same beacon as beaconId
- **GIVEN** a layout with the beacons `{beaconId:"B1"}` and `{beaconCode:"B1"}`
- **WHEN** `validate` runs
- **THEN** it throws a 400 whose message ends with `.beaconId ist doppelt vorhanden.`

#### Scenario: Blank beaconId falls back to beaconCode
- **GIVEN** a layout with the beacons `{beaconId:"  ", beaconCode:"B1"}` and `{beaconCode:"B1"}`
- **WHEN** `validate` runs
- **THEN** it is rejected with `.beaconId ist doppelt vorhanden.`

#### Scenario: identityKey fallback
- **GIVEN** a layout with `{beaconId:"<uuid32>:1:1"}` and `{identityKey:"<uuid32>:1:1"}`
- **WHEN** `validate` runs
- **THEN** it is rejected with `.beaconId ist doppelt vorhanden.`

#### Scenario: Case differs
- **GIVEN** a layout with `{beaconId:"B1"}` and `{beaconId:"b1"}`
- **WHEN** `validate` runs
- **THEN** it is accepted, as the registry compares case-sensitively

#### Scenario: Only the first resolved key counts
- **GIVEN** a layout with `{beaconId:"B1", beaconCode:"X"}` and `{beaconCode:"X"}`
- **WHEN** `validate` runs
- **THEN** it is accepted

#### Scenario: Format error wins over alias duplicate
- **GIVEN** a layout with `{beaconId:"B1"}` and `{beaconId:"B1 ", major:1}` (major without minor)
- **WHEN** `validate` runs
- **THEN** the message is `elements[1] benoetigt Major und Minor gemeinsam.`, not the alias message, because the alias check runs after every other check of the element

#### Scenario: Existing rejections keep their message
- **GIVEN** two beacons with the same `identityKey`, or the same `beaconId` string, or the same uuid, major and minor under different ids
- **WHEN** `validate` runs
- **THEN** the message is the one it was before (`.identityKey ist doppelt vorhanden.` or `.beaconId ist doppelt vorhanden.`)

#### Scenario: Parity fixture carries the rule
- **GIVEN** the five new cases in `layout-document-parity.json`
- **WHEN** `LayoutDocumentParityTest` and `test_layout_parity.py` run
- **THEN** the backend rejects the alias cases with the literal of message `beacon-id-duplicate`, the Python copy accepts them under divergence `D-01` (not stale), and both sides accept the two control cases

#### Scenario: Generator layouts contain no beacon
- **GIVEN** the five committed `tools/sim-lab/storegen/fixtures/*.layout.json`
- **WHEN** the parity pytest inspects their elements
- **THEN** none has type `beacon` or a `beaconId`, `beaconCode` or `identityKey` key, and the backend still accepts all five
