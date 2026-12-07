## ADDED Requirements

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
