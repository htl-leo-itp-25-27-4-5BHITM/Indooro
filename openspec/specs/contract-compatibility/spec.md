# contract-compatibility Specification

## Purpose
Defines the breaking-change check of the shared API contract: static rules, the oasdiff run, the attributed ledger of accepted changes and the `--suggest-ledger` helper. Implemented in `scripts/contract/check-breaking.mjs` and `api/openapi/oasdiff-accepted-breaking.txt`; run by the `contract` job of `.github/workflows/ci.yaml`.
## Requirements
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

### Requirement: The breaking-change check can be run locally and in CI with one command

The repository SHALL provide `npm run contract:breaking`, which compares `openspec/specs/shared-api/openapi.yaml` of the working tree with the same file at a base git ref (`--base-ref`, default `origin/main`), applies the static rules of this capability, and then runs `oasdiff breaking` in the pinned container with the accepted-breaking ledger. The CI job `contract` SHALL call this command for pull requests instead of an inline `oasdiff` invocation. `npm run contract:breaking:static` SHALL run only the static rules and need no Docker.

#### Scenario: Author runs the check before pushing

- **GIVEN** a clone with the base branch fetched and a Docker daemon
- **WHEN** the author runs `npm run contract:breaking -- --base-ref origin/main`
- **THEN** the static rules run first, then `oasdiff breaking` with `--fail-on ERR` and the ledger, and the exit code is `0` only if both pass

#### Scenario: Static rules without Docker

- **GIVEN** no Docker daemon
- **WHEN** the author runs `npm run contract:breaking:static -- --base-ref origin/main`
- **THEN** only the static rules run and the exit code is `0` when no rule reports an error

### Requirement: The check never succeeds when oasdiff did not run

When `oasdiff` cannot be started (no `docker` executable, no daemon, container start failure) and `--static-only` was not given, the command SHALL print the static results, state that the breaking-change comparison did not run, and exit with code `3`. It SHALL NOT exit with `0`.

#### Scenario: Docker missing

- **GIVEN** `INDOORO_OASDIFF_CMD` is unset and `docker` is not on the path
- **WHEN** `npm run contract:breaking -- --base-ref origin/main` runs
- **THEN** the output says that oasdiff did not run and the exit code is `3`

#### Scenario: oasdiff reports a breaking change

- **GIVEN** the oasdiff command exits non-zero with a finding that is not in the ledger
- **WHEN** the command runs without `--static-only`
- **THEN** the exit code is `2`

### Requirement: Accepted breaking changes are attributed and existing blocks are closed

Every entry of `api/openapi/oasdiff-accepted-breaking.txt` SHALL match `METHOD /path message` and occur once, and SHALL be below a marker line `# @accepted <YYYY-MM-DD> <PR|issue> #<number>: <reason>` with a valid calendar date and a reason of at least 10 characters. Against the ledger at the base ref, an entry that is new in the working tree SHALL be in a block whose marker line does not exist at the base ref. Entries MAY be removed from any block. The ledger SHALL be handed to `oasdiff --err-ignore` without comment and blank lines.

#### Scenario: Entry without a marker

- **GIVEN** a ledger line `GET /api/products the response property x became nullable` above the first marker
- **WHEN** the static rules run
- **THEN** rule R2 reports an error that names the line

#### Scenario: Entry appended to an old block

- **GIVEN** the base ledger contains the marker `# @accepted 2026-11-04 PR #204: nine readiness finding codes added`
- **AND** the working tree adds an entry below that same marker
- **WHEN** the static rules run
- **THEN** rule R3 reports an error asking for a new marker

#### Scenario: New block with a new entry

- **GIVEN** the working tree adds `# @accepted 2026-12-10 PR #350: error envelope members` and one entry below it
- **WHEN** the static rules run
- **THEN** no ledger rule reports an error

#### Scenario: Impossible date

- **GIVEN** a marker with the date `2026-02-30`
- **WHEN** the static rules run
- **THEN** rule R2 reports an error

### Requirement: Operations are removed only after they were deprecated

An operation (HTTP method and path) that exists in the base contract and is missing in the working-tree contract SHALL be reported as an error (rule R4) unless the base operation has `deprecated: true`. A ledger entry SHALL NOT change this result.

#### Scenario: Removing a live operation

- **GIVEN** the base contract has `GET /api/regions` without `deprecated`
- **AND** the working tree no longer has it
- **WHEN** the static rules run
- **THEN** rule R4 reports an error that names `GET /api/regions`, even if the ledger contains a line for it

#### Scenario: Removing a deprecated operation

- **GIVEN** the base operation `POST /api/mobile/upsell/suggestions` has `deprecated: true`
- **AND** the working tree no longer has it
- **WHEN** the static rules run
- **THEN** rule R4 reports no error

### Requirement: Versions are expressed by path prefix without documenting the v1 alias

Every path in the contract SHALL either start with `/api/` and no version segment (the v1 alias), or start with `/api/v<N>/` with `N` an integer of at least 2. A path that starts with `/api/v1/` or `/api/v0/` SHALL be reported as an error (rule R5).

#### Scenario: Alias path written out

- **GIVEN** the working-tree contract contains the path `/api/v1/stores`
- **WHEN** the static rules run
- **THEN** rule R5 reports an error that says v1 is documented without prefix

#### Scenario: Explicit second version

- **GIVEN** the working-tree contract adds `/api/v2/mobile/upsell/plan`
- **WHEN** the static rules run
- **THEN** rule R5 reports no error for that path

### Requirement: The contract revision does not go backwards and follows changes

`info.version` SHALL match `YYYY.MM.DD` with an optional `.N` counter and SHALL NOT be lower than at the base ref (rule R6, error). When the parsed contract, ignoring `info.version`, differs from the base and `info.version` is equal to the base, the check SHALL report a warning; with `--strict-version` it SHALL report an error. Formatting-only changes (comments, whitespace) SHALL NOT count as a contract change.

#### Scenario: Version lowered

- **GIVEN** the base has `info.version: "2026.10.12"` and the working tree has `"2026.09.30"`
- **WHEN** the static rules run
- **THEN** rule R6 reports an error

#### Scenario: Changed contract, same version

- **GIVEN** a new optional property was added and `info.version` is unchanged
- **WHEN** the static rules run without `--strict-version`
- **THEN** rule R6 reports a warning and the exit code is not changed by it

#### Scenario: Changed contract, same version, strict

- **GIVEN** the same working tree
- **WHEN** the static rules run with `--strict-version`
- **THEN** rule R6 reports an error and the exit code is `1`

#### Scenario: Comment-only edit

- **GIVEN** only YAML comments of the contract changed
- **WHEN** the static rules run with `--strict-version`
- **THEN** rule R6 reports nothing

