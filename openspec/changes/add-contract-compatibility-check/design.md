## Context

Facts verified in the worktree:

- `ci.yaml` job `contract` (`runs-on: ubuntu-latest`, `fetch-depth: 0`) runs, on `pull_request` only: `git show "origin/${{ github.base_ref }}:openspec/specs/shared-api/openapi.yaml" > .oasdiff/base-openapi.yaml`, then `docker run --rm -v "$PWD":/w -w /w tufin/oasdiff@sha256:6263a96dd2ef0726c54e21fea9b8e1607eac4841add0079324b424c1f52b819c breaking <base> <head> --fail-on ERR --err-ignore api/openapi/oasdiff-accepted-breaking.txt --format githubactions`. `.oasdiff/` is in `.gitignore`.
- The `pull_request` trigger of `ci.yaml` has `branches: [ "main", "master" ]`. A pull request against `eng/integration` does not start this workflow.
- The ledger `api/openapi/oasdiff-accepted-breaking.txt` has 19 comment lines and 74 entries of the form `METHOD /path <oasdiff message>`. Four groups carry comments: 2026-10-18 for PR #162 (layout element typing, paging bounds, beacon bounds), 2026-11-04 for PR #204 (nine readiness enum values), 2026-11-25 "polish-platform-consistency P1" (twelve `POST ... removed the success response with the status 200` entries, introduced with #231, no PR number in the comment) and an undated comment for `POST /api/convert/pdf-to-json` x3 plus `POST /api/export/pdf` x1 (introduced with #262; found with `git log -S`).
- The reviewed contract `openspec/specs/shared-api/openapi.yaml` is OpenAPI 3.1, `info.version: "2026.10.12"` (a date, not semver), 84 path items, all under `/api/...` (no `/api/v1/...` path), four operations with `deprecated: true`. Its description says routes under `/api/` are also served under `/api/v1/`.
- `scripts/contract/*.test.mjs` run through `npm run contract:test` (`node --test`). `yaml` is a root devDependency; `check-parity.mjs` shows the loading style (`parse` from `yaml`, ESM, exported functions plus a CLI guard).
- No `oasdiff` binary and no Docker daemon in the cloud Linux environment (`docker info` fails: no daemon). Anything that runs the container is therefore not testable there.

## Goals / Non-Goals

Goals:

1. One command, `npm run contract:breaking`, that does exactly what CI does, so authors can run it before pushing.
2. A ledger whose every entry can be traced to a PR or issue, and that cannot grow silently.
3. The three policy rules of section 3.4a that can be checked from the two YAML files alone, without a runtime.
4. No false green: if the tool could not run, the result is not success.

Non-goals: a new diff engine (oasdiff stays), stale-entry reports, Sunset date enforcement, changing which branches trigger `ci.yaml`, any change to the contract content.

## Decisions

### D1. Keep oasdiff, add a thin Node wrapper

Alternatives: (a) a Node diff library instead of oasdiff (new dependency, different findings than today, loses the accepted ledger semantics); (b) leave the inline shell step and only add a validator (authors still cannot run the real check). Chosen: `scripts/contract/check-breaking.mjs` runs static rules first, then the same pinned container. The digest constant moves from the workflow into the script. Exit codes: `0` ok, `1` static rule violation, `2` oasdiff reported breaking changes, `3` oasdiff could not run (no Docker, container failed to start) or usage error. Environment variable `INDOORO_OASDIFF_CMD` (a path to an executable that takes the same arguments as `oasdiff`) replaces the `docker run ...` prefix; it exists for the unit tests (a stub script) and for developers with a local `oasdiff` binary.

The ledger is passed to oasdiff as a temporary copy without comment and blank lines (written to `.oasdiff/ledger.txt`), so the structured comments of D2 cannot influence oasdiff's own parsing. Whether oasdiff skips `#` lines itself is not verified; stripping makes the question irrelevant.

Base files: `--base-ref REF` reads `git show REF:openspec/specs/shared-api/openapi.yaml` and `git show REF:api/openapi/oasdiff-accepted-breaking.txt`. A missing ledger at the base (older branch) counts as empty. `--base-file PATH` (contract only, ledger base empty unless `--base-ledger PATH`) serves tests and offline use. Default for `--base-ref` is `origin/main`.

### D2. Ledger structure (R1 to R3)

Format after this change:

```
# header comments (free text)
# @accepted 2026-10-18 PR #162: LayoutElement typing, paging bounds, beacon bounds
GET /api/layout/history for the `query` request parameter `limit`, the max was set to `50.00`
...
# @accepted 2026-11-04 PR #204: nine readiness finding codes added to the response enum
GET /api/stores/{storeId}/readiness added the new `BEACON_IDENTITY_DUPLICATE` enum value ...
```

- R1 format: every non-comment, non-blank line matches `^(GET|PUT|POST|PATCH|DELETE|HEAD|OPTIONS) /\S* \S.*$`, has no trailing whitespace and occurs once in the file.
- R2 attribution: every entry is below a marker. `# @accepted <YYYY-MM-DD> <ref>: <reason>` requires a real calendar date, a ref that matches `^(PR|issue) #\d+$` and a non-empty reason of at least 10 characters. An entry above the first marker is an error.
- R3 closed blocks: a block is identified by its marker line text. Against the base ledger, every entry that is new in the head must be in a block whose marker is not present in the base ledger. Existing blocks can lose entries, never gain them. If the base ledger has no markers (the first run after this change), R3 is skipped and all blocks count as new, which is why the restructuring keeps all 74 entry lines byte-identical.

Alternative considered: one ledger file per block. Rejected: `--err-ignore` takes one file and the existing file name is referenced from `ci.yaml`, `.gitignore`-adjacent docs and the PR history.

Attribution of the existing 74 entries is done by the implementer: the PR #162 and PR #204 groups follow the existing comments; the twelve `removed the success response ... 200` entries belong to the create-POST change #231 (`201 Created`, `git log -S"removed the success response"`), the four `pdf-to-json` and `export/pdf` entries to #262. Where an existing comment gives a date (2026-10-18, 2026-11-04, 2026-11-25) that date is kept; otherwise the dates are the commit dates (`git log -1 --format=%ad --date=short <sha>`). An entry whose origin cannot be confirmed with `git log -S` is reported in the pull request, not invented. The planner verified only that these commits exist in this clone; marker dates and exact grouping are the implementer's to confirm.

### D3. Operation removal rule (R4)

Input: base contract and head contract. An operation key is `METHOD path` for each HTTP method key under `paths.<path>`. Rule: every key present in the base and absent in the head is an error unless the base operation has `deprecated: true`. The message names the operation and says: "add the replacement under a new version or mark the operation deprecated in a first change, keep it for the Sunset period, remove it in a later change".

This is independent of the ledger: an accepted ledger line cannot make a removal pass the static rule. It deliberately does not check the Sunset period: the contract has no sunset date (`grep -n "Sunset\|x-sunset" openspec/specs/shared-api/openapi.yaml` shows only the prose in `info.description`; the dates are backend configuration read by `ApiResponseHeadersFilter`). Open question 2.

### D4. Version prefix rule (R5)

Every key of `paths` in the head contract must match `^/api/(?!v\d+(/|$))` (unversioned, the v1 alias) or `^/api/v([2-9]|[1-9]\d+)/`. A path starting with `/api/v1/` or `/api/v0/` is an error: v1 is documented once, without prefix, and served under both by the alias filter. This protects the alias design of `establish-shared-api-contract` and is the only way an explicit `/api/v2` operation can appear. It does not decide when a v2 is allowed; the breaking-change check does (a new path is additive).

### D5. Contract revision rule (R6)

`info.version` must match `^\d{4}\.\d{2}\.\d{2}(\.\d+)?$` (the existing value `2026.10.12` is valid; the optional last number allows a second revision on the same day). Compared as a numeric tuple (year, month, day, counter with default 0) against the base:

- head < base: always an error (R6a).
- head == base while the contract differs from the base after removing `info.version` from both and deep-comparing: a warning "contract changed, raise info.version" (R6b). With `--strict-version` it is an error.
- format violation: always an error.

Why warning by default: most queued contract changes (EP-38, EP-41, EP-43, EP-50, and others) do not list a version bump in their tasks, and the ledger-attributed history shows the field was last moved on 2026-10-12 although the contract changed afterwards (readiness enums, 2026-11-04). Making R6b an error now would turn every one of those changes red at its first pull request. The team can switch CI to `--strict-version` later (open question 1); that is a one-line change in `ci.yaml`.

Comparison of "contract differs" uses structural deep equality of the parsed YAML (no text diff), so comment and whitespace edits do not count.

### D6. Output

Static rule messages are printed as `::error file=<path>,line=<n>::<message>` when `--format githubactions` is given (the line is known for ledger rules, omitted for contract rules) and as `ERROR <rule> <message>` otherwise. Warnings use `::warning`. The oasdiff run keeps `--format githubactions` in CI and `text` locally (`--format` is passed through).

## Data shapes

`parseLedger(text) -> { entries: [{ line, text, method, path, block }], blocks: [{ marker, line, date, ref, reason }], problems: [{ rule, line, message }] }`

`checkLedger({ headText, baseText }) -> problems[]` (R1 to R3; `baseText` may be empty)

`checkRemovals(baseDoc, headDoc) -> problems[]` (R4); `checkPathPrefixes(headDoc) -> problems[]` (R5); `checkRevision(baseDoc, headDoc, { strict }) -> problems[]` with `severity: "error" | "warning"` (R6).

A problem is `{ rule: "R1".."R6", severity, line?, message }`. The CLI exits `1` when any problem has severity `error`.

## Error cases

- Base ref cannot be resolved (`git show` fails): exit 3 with the git message ("fetch the base branch, CI uses fetch-depth 0").
- Head contract or ledger missing or unparsable YAML: exit 3 with the parse error.
- Docker not installed or daemon down, with `--static-only` absent: static rules still run and print; the final status is exit 3 "oasdiff did not run, result incomplete". `--static-only` is the explicit way to skip the container.
- Marker date like `2026-02-30`: error R2 (calendar check with `Date.UTC` round trip).

## Risks / Trade-offs

- Restructuring the ledger touches a file that other contract changes edit (EP-50 will add entries). Mitigation: the lane rule (contract changes one at a time), the entry lines stay byte-identical so a rebase conflict is limited to comment lines, and EP-50 lists this change as a soft predecessor.
- R4 blocks removal of non-deprecated operations even when the team has agreed it. The escape is the documented two-step process (deprecate first). A real emergency removal needs a code change of the rule or `--skip` flag; no skip flag is provided on purpose.
- R3 compares entries by text. If oasdiff changes its message wording in a newer image, every entry changes; that is a deliberate review point when the digest is bumped.
- The Docker part is untested in the cloud environment; the stub-based tests cover argument construction, exit-code mapping and the ledger copy, not oasdiff's behaviour.

## Migration

1. Land the scripts and tests first (R2 requires markers, so the ledger edit is in the same commit as the rule).
2. Restructure the ledger (markers only, entries unchanged; `diff <(grep -v '^#' old) <(grep -v '^#' new)` is empty).
3. Switch the `ci.yaml` step. First run on GitHub is a human task (Docker image pull, `fetch-depth`, exit-code mapping).
4. No rollback needed beyond reverting the step to the inline command.

## Open questions for the team

1. Promote R6b (contract changed but `info.version` not raised) from warning to error in CI (`--strict-version`)? Needs agreement that every contract change bumps the date, and a task line in every contract-touching change.
2. Where should the Sunset date of a deprecated operation live so the removal rule can check the six-month minimum (for example an `x-indooro-sunset: <date>` extension on the four deprecated operations, set from the backend configuration)? Until then R4 only requires `deprecated: true`.
3. Should the check also run for pull requests whose base is `eng/integration`? This is the `pull_request.branches` list of `ci.yaml`, owned by the same question 1 of EP-28. The script works for any base ref; only the trigger is missing.
4. After a ledger block's change is on `main`, its entries are obsolete. Who removes them, and should a later change add a stale-entry report once the exact `oasdiff` finding format of the pinned image is known (not verified here)?
