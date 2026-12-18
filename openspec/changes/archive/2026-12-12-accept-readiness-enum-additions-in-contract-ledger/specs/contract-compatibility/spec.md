## ADDED Requirements

### Requirement: Accepted enum growth is recorded as a new attributed ledger block

When the response contract of an operation gains enum values and the team accepts the growth, `api/openapi/oasdiff-accepted-breaking.txt` SHALL contain the oasdiff findings as entries below a new marker `# @accepted <YYYY-MM-DD> <PR|issue> #<number>: <reason>` that names the change that introduced them. Entries of blocks that exist at the base ref SHALL NOT be extended. The seven readiness finding codes `AISLE_TOO_NARROW`, `CHECKOUT_NOT_CONNECTED`, `ENTRANCE_NOT_CONNECTED`, `REACHABILITY_NOT_COMPUTED`, `SHELF_ACCESS_BLOCKED`, `SHELF_UNREACHABLE` and `WALKABLE_DISCONNECTED` of `GET /api/stores/{storeId}/readiness` SHALL be recorded this way, naming PR #289.

#### Scenario: Seven readiness codes accepted against main

- **GIVEN** the ledger contains the new block for PR #289 with the seven entries
- **AND** the base is the contract of `origin/main`
- **WHEN** `npm run contract:breaking -- --base-ref origin/main` runs with a Docker daemon
- **THEN** the static rules report no error and oasdiff reports no breaking change, and the exit code is `0`

#### Scenario: Block is new against the integration branch

- **GIVEN** the ledger of `origin/eng/integration` has no marker naming PR #289
- **WHEN** `npm run contract:breaking:static -- --base-ref origin/eng/integration` runs
- **THEN** rule R3 reports no error for the new block

#### Scenario: Entry text matches oasdiff

- **GIVEN** the seven entries
- **WHEN** each is compared with the oasdiff message for the same code
- **THEN** each reads ``GET /api/stores/{storeId}/readiness added the new `<CODE>` enum value to the `findings/items/code` response property for the response status `200` ``

#### Scenario: Missing entry is still reported

- **GIVEN** the block with one of the seven entries removed
- **WHEN** `npm run contract:breaking -- --base-ref origin/main` runs
- **THEN** oasdiff reports one error for the removed code and the exit code is `2`

### Requirement: The check can print the ledger lines for findings that are not accepted yet

`check-breaking.mjs` SHALL accept `--suggest-ledger` (script `npm run contract:breaking:suggest`). It SHALL run the static rules and the oasdiff comparison with `--format json` and the current ledger, and print a marker template followed by one line `<METHOD> <path> <text>` for every finding of level error that the ledger does not accept, sorted and without duplicates. It SHALL NOT modify any file. The exit code SHALL be `0` when no line is printed, `2` when lines were printed and `3` when oasdiff did not run or the output was not JSON. The option SHALL NOT be combined with `--static-only`.

#### Scenario: Findings become ledger lines

- **GIVEN** an oasdiff command (stub) that prints a JSON array with two level-3 findings and one level-2 finding
- **WHEN** `check-breaking.mjs --suggest-ledger` runs against it
- **THEN** the output contains the marker template and exactly two lines of the form `METHOD /path text`, sorted
- **AND** the exit code is `2` and no file was changed

#### Scenario: Nothing to accept

- **GIVEN** an oasdiff command (stub) that prints `[]`
- **WHEN** `check-breaking.mjs --suggest-ledger` runs
- **THEN** no ledger line is printed and the exit code is `0`

#### Scenario: Duplicate findings are listed once

- **GIVEN** a stub that prints the same finding twice
- **WHEN** `check-breaking.mjs --suggest-ledger` runs
- **THEN** the line appears once

#### Scenario: oasdiff did not run

- **GIVEN** `INDOORO_OASDIFF_CMD=/nonexistent`
- **WHEN** `check-breaking.mjs --suggest-ledger` runs
- **THEN** the output says that oasdiff did not run and the exit code is `3`

#### Scenario: Not JSON

- **GIVEN** a stub that prints plain text and exits `0`
- **WHEN** `check-breaking.mjs --suggest-ledger` runs
- **THEN** the exit code is `3` and the message says the output was not JSON

#### Scenario: Incompatible options

- **WHEN** `check-breaking.mjs --suggest-ledger --static-only` runs
- **THEN** the exit code is `3` with a usage message

### Requirement: Growth of the shared error code enum is accepted through the ledger

An addition to the `ApiErrorResponse.code` enum SHALL be accepted by one new ledger block whose reason names the added code(s) and the append-only rule of that enum, with entries produced by `--suggest-ledger`. Renaming or removing a code SHALL NOT be accepted this way (the schema description states that a code is never renamed or reused). The header of the ledger file SHALL describe this procedure in at most five added lines.

#### Scenario: One new error code

- **GIVEN** a contract that appends one value to `ApiErrorResponse.code` and oasdiff reports one finding per operation and status that references the schema
- **WHEN** the author runs `npm run contract:breaking:suggest -- --base-ref origin/main` and commits the printed lines under a new marker
- **THEN** `npm run contract:breaking -- --base-ref origin/main` exits `0`

#### Scenario: Header documents the procedure

- **WHEN** a reader opens `api/openapi/oasdiff-accepted-breaking.txt`
- **THEN** the header comment names `npm run contract:breaking:suggest` and says that a new marker is needed per acceptance
