## ADDED Requirements

### Requirement: Backend layout rejection rules are covered by the parity inventory
Every rejection rule of `LayoutDocumentValidator` SHALL have an entry in the parity inventory `tools/sim-lab/storegen/parity/layout-document-parity.json` and at least one case that the validator rejects with a message containing the entry's fragment. The backend test `LayoutDocumentParityTest` SHALL fail if a case's verdict or rejecting message differs from the file.

#### Scenario: Rejected case carries its rule
- **GIVEN** the case `id-duplicate` with rule `id-duplicate`
- **WHEN** `LayoutDocumentParityTest` runs it through the publish sequence
- **THEN** the validator throws a 400 whose message contains the fragment `ist doppelt vorhanden`

#### Scenario: Reworded message
- **GIVEN** the message of rule `id-duplicate` is reworded in `LayoutDocumentValidator.java`
- **WHEN** `LayoutDocumentParityTest` runs
- **THEN** it fails naming the case id and the expected fragment

#### Scenario: Element count limit
- **GIVEN** the expanded case with 5001 elements and the case with 5000 elements
- **WHEN** both run through `validate`
- **THEN** the first is rejected with the fragment of rule `element-count` and the second is accepted
