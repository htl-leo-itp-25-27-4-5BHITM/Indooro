## Why

The CI job `contract` in `.github/workflows/ci.yaml` already runs a breaking-change check, and the policy exists in prose. This change does not add a second check. It closes the three gaps that remain around the existing one (all verified in this worktree):

- **No way to run the check outside CI.** The `oasdiff` call is inline shell in `ci.yaml` (step "Breaking-change check against the target branch": `git show origin/<base>:openspec/specs/shared-api/openapi.yaml`, then `docker run tufin/oasdiff@sha256:6263a96d...`). `package.json` has `contract:lint`, `contract:parity`, `contract:types:check`, `contract:mobile:check` but nothing for breaking changes. A contract author cannot try the check before pushing, and the pinned image digest lives only in the workflow. The audit notes the step "needs the Docker CLI with a daemon" (`docs/engineering/audit/04-tests-ci-openspec.md`, Linux-runnable table).
- **The ledger of accepted breaking changes is unguarded.** `api/openapi/oasdiff-accepted-breaking.txt` (93 lines: 19 comment lines and 74 entries) is passed to `oasdiff --err-ignore`. Any pull request can add a line and the job turns green. Its header demands "only add lines for reviewed, intentional changes and name the PR", but nothing checks it. Four groups have comments, but only two name a PR (#162, #204); the 12 lines "removed the success response with the status `200`" for `POST` operations are explained as "polish-platform-consistency P1" (2026-11-25, no PR number; `git log -S` traces them to #231), the 4 lines for `POST /api/convert/pdf-to-json` and `POST /api/export/pdf` have a comment without date or PR (traced to #262), and the machine cannot tie an entry to its block.
- **The versioning rule is prose only.** `docs/audit/MODERNIZATION_BLUEPRINT.md` section 3.4a and `DEPLOYMENT.md` ("API-Versionierung") say: additive changes stay in v1, breaking changes only as `/api/v2/...` with v1 running in parallel, deprecated operations stay at least six months. `oasdiff` knows none of this project-specific policy. Nothing stops a pull request from deleting a non-deprecated operation and accepting the finding in the ledger, from documenting `/api/v1/...` as a separate path (the contract text says `/api/...` is the v1 alias), or from lowering `info.version`.

Already covered elsewhere and not repeated: parity between the generated Quarkus document and the reviewed contract (`scripts/contract/check-parity.mjs`, `establish-shared-api-contract`), lint (`redocly.yaml`), generated type freshness, the `/api/v1` alias and `Deprecation`/`Sunset` runtime filters (`establish-shared-api-contract` groups 2 and 4), the error envelope (EP-50 `unify-api-error-model`), CI test coverage (EP-28 `extend-ci-test-coverage`).

## What Changes

- New module `scripts/contract/compat-rules.mjs` with pure functions: ledger parser and validator, operation-removal rule, path-prefix rule, contract-revision rule. Unit tests in `scripts/contract/compat-rules.test.mjs` with fixtures under `scripts/contract/fixtures/compat/`.
- New CLI `scripts/contract/check-breaking.mjs`, wired as `npm run contract:breaking` (static rules, then `oasdiff` in the pinned container) and `npm run contract:breaking:static` (static rules only, no Docker). It takes `--base-ref <git ref>` or `--base-file <path>`. It never reports success when `oasdiff` could not run (exit code 3).
- The ledger gets a machine-readable structure: one `# @accepted <date> <PR or issue ref>: <reason>` marker per block, every entry below a marker. A block that already exists on the base branch is closed: new entries must open a new block.
- `ci.yaml` job `contract`: the inline `oasdiff` step is replaced by `npm run contract:breaking -- --base-ref "origin/${{ github.base_ref }}"`. The image digest moves into the script, unchanged.
- Rules enforced (details in `design.md`): R1 ledger format, R2 attribution, R3 existing blocks are closed against the base ledger, R4 no removal of an operation that is not `deprecated: true` in the base contract, R5 no `/api/v1/...` paths in the contract and only `/api/v<N>/...` with N >= 2 as explicit versions, R6 `info.version` must not decrease and must be raised when the contract changed (a warning by default, an error with `--strict-version`).

## Capabilities

### New Capabilities

- `contract-compatibility`: how contract changes are checked against the base branch, how accepted breaking changes are recorded, and the versioning rules that are machine-checked.

### Modified Capabilities

- None. `establish-shared-api-contract` ADDS the requirement "Breaking contract changes require a new API version" to `shared-api` and is not archived yet. This change does not touch that text; it adds the enforcement details in its own capability so that archive order does not matter.

## Impact

- Files: new `scripts/contract/compat-rules.mjs`, `scripts/contract/compat-rules.test.mjs`, `scripts/contract/check-breaking.mjs`, `scripts/contract/check-breaking.test.mjs`, `scripts/contract/fixtures/compat/**`; edited `package.json` (two scripts), `.github/workflows/ci.yaml` (one step of job `contract`), `api/openapi/oasdiff-accepted-breaking.txt` (comments and block markers; the 74 entries stay byte-identical).
- API, database, Flyway, generated types, `openspec/specs/shared-api/openapi.yaml`: unchanged. The `contract:test` glob `scripts/contract/*.test.mjs` already picks up the new tests.
- Dependencies by EP id: none hard. Soft EP-28: it edits `ci.yaml` (upload steps in `backend-test`, no change to the `contract` job) and, if it lands first, `.github/test-inventory.json`; the new tests are covered by the existing `contract:test` entry, so no inventory change is expected. Both are in lane `ci` and are implemented one after the other, in either order; the second one rebases `ci.yaml`. EP-50 (`unify-api-error-model`) lists this change as soft predecessor: it will add ledger entries, and it should add them in the new block format.
- Lane `ci` (as decided for this plan); because `api/openapi/**` and `scripts/contract/**` are also touched, the contract rule applies as well: do not start while another change with `lane: contract` is `in-progress`.
- New dependencies: none (Node 22 built-ins and `yaml`, already a root devDependency; `oasdiff` stays the pinned container).
- Cloud class: 1. The static rules and their tests run on Linux. The `oasdiff` container run needs a Docker daemon and is tagged `(Lokal: Docker)` or `(Mensch: first CI run)`.
- Not in this change: running the check on pull requests whose base is `eng/integration` (the `pull_request` trigger of `ci.yaml` lists only `main` and `master`; EP-28 names this as its open question 1, and changing it is a team decision about the whole workflow), a report of stale ledger entries (needs the exact `oasdiff` message format, see open questions), enforcing the six-month Sunset (the date lives in backend configuration, not in the contract), compatibility of the generated Quarkus document (covered by parity), `/api/v2` runtime support, Swift or TypeScript client compatibility.
