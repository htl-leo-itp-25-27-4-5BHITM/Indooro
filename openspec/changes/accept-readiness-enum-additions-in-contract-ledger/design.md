## Context

Verified in the worktree (base `origin/eng/integration` 564644e3):

- `npm run contract:breaking -- --base-ref origin/main` (Docker works in the planning session): static rules ok, then oasdiff `7 changes: 7 error`, all `[response-property-enum-value-added]` on `GET /api/stores/{storeId}/readiness`, message form ``added the new `<CODE>` enum value to the `findings/items/code` response property for the response status `200` ``.
- The seven codes are the ones that PR #289 added to `ReadinessFinding.code` (`openapi.yaml` line 4249, 27 values; `main` has the first 20). `git log -S<CODE> -- openspec/specs/shared-api/openapi.yaml` gives commit `3c3ca13f` (2026-12-05, PR #289) for `AISLE_TOO_NARROW`, `CHECKOUT_NOT_CONNECTED` and `SHELF_UNREACHABLE`; the proposal of EP-12 lists all seven (`openspec/changes/add-layout-reachability-validation/proposal.md` line 14).
- Consumers of the readiness response: `admin-ui` (`admin-ui/src/api/readiness.ts`, `readiness.ts`, `storeSetup.ts`, editor `reachability.ts` and `ReachabilityPanel.tsx`) and the legacy admin scripts `backend/indooro_server/src/main/resources/META-INF/resources/admin/core.js` and `app.js`. No Swift or customer-web file mentions readiness (`grep -rln readiness` over `*.swift`, `*.ts`, `*.tsx`, `*.js`, `*.html`). The same statement is made for the first block in the ledger header ("Only admin-ui reads this API; iOS and customer web do not").
- Ledger today: `api/openapi/oasdiff-accepted-breaking.txt` has the EP-67 block format (`# @accepted <YYYY-MM-DD> PR #<n>: <reason>`, closed blocks, R1 to R3). Blocks exist for PR #162, #204, #231, #262. A new block named after PR #289 is not in the base ledger on `main` (the base ledger has no markers at all, so R3 is skipped against `origin/main`; against `origin/eng/integration` the block is new and R3 passes).
- `info.version`: `"2026.12.06"` (integration) against `"2026.10.12"` (main); `contract:breaking:static --base-ref origin/main`: 0 errors, 0 warnings. R6 needs no action.
- `ApiErrorResponse.code` (`openapi.yaml` from line 2915): `type: string`, `enum` of 16 values, description "Stable machine code. Append-only; a code is never renamed or reused." Pinned by `scripts/contract/error-envelope.test.mjs` ("code enumeration equals the pinned list and ApiErrorCode.java"). Experiment (scratch copy of the contract, then reverted): one extra enum value gives 270 oasdiff errors on 111 distinct operations against the integration contract, message ``added the new `X` enum value to the `code` response property for the response status `400` `` and so on for each status of each operation.
- oasdiff `--format json` (pinned image v1.33.0) prints an array of findings with the fields `id`, `text`, `comment`, `level`, `operation`, `path`, `section`; `operation path text` joined by single spaces is exactly the ledger line form. The JSON output respects `--err-ignore` (a run against `main` with the current 74-entry ledger prints 7 findings, not 81).
- `oasdiff` knows `x-extensible-enum` ("If the value set is meant to grow, declare it with x-extensible-enum", from the finding text). Scratch run: replacing `enum:` by `x-extensible-enum:` on `ApiErrorResponse.code` and then adding a value gave "No breaking changes" in both steps. Side effects (see D4): `contract:types:check` and `contract:mobile:check` turn stale, the generated TypeScript type of `code` becomes `string`, and the error-envelope test would need a new way to read the list.

## Goals / Non-Goals

Goals:

1. The release PR from `eng/integration` to `main` passes the `contract` job for the seven readiness codes, with a recorded, attributed acceptance.
2. The next enum growth of the shared error code (or any other widely referenced enum) can be accepted without typing hundreds of lines.
3. The acceptance is a visible human decision, not an agent's silent edit.

Non-goals: changing the contract, the readiness enum, the error enum, the generated types, the workflow trigger; deciding whether enums should be extensible (open question 2).

## Decisions

### D1. Accept the seven additions as an attributed block (recommended), do not change the contract

The readiness change is additive in practice: the server answers more codes, and the only consumer (admin-ui) maps codes to German text with a code table. Rejected alternatives: (a) `x-extensible-enum` on `ReadinessFinding.code` now (changes generated types and clients for a one-off, see D4); (b) a `/api/v2` readiness path (disproportionate, the response is an additive enum growth read by one UI); (c) leaving it for the release PR author (the finding is known today and needs a reviewed reason; PR #362 and `HUMAN-TODO.md` already flag it).

The block, inserted at the end of the entries (a `#` separator line like the existing blocks), reads:

```
#
# Accepted <YYYY-MM-DD> for PR #289 (EP-12): seven readiness finding codes for reachability validation added to the
# response enum. Only admin-ui (and the legacy admin scripts) read this API; iOS and customer web do not.
# @accepted <YYYY-MM-DD> PR #289: seven readiness finding codes for reachability validation added to the response enum
GET /api/stores/{storeId}/readiness added the new `AISLE_TOO_NARROW` enum value to the `findings/items/code` response property for the response status `200`
... (7 lines, alphabetical, as printed by oasdiff)
```

The date is the day the block is written (the day of the human approval, D3), not the day of PR #289. The marker names PR #289, the change that introduced the findings (the ledger rule EP-67 R2 wants a PR or issue that the entry belongs to). If the team prefers the block to name the release PR to `main`, the number does not exist yet; then the marker names `issue #<n>` of the release tracking issue, which is allowed by R2 (open question 1).

### D2. `--suggest-ledger` prints, never writes

`node scripts/contract/check-breaking.mjs --suggest-ledger --base-ref origin/main` runs static rules as today, then oasdiff with `--format json` (same arguments as the normal run, ledger copy without comments passed to `--err-ignore`) and prints:

```
# @accepted <YYYY-MM-DD> PR #<n>: <reason, at least 10 characters>
GET /api/... text
```

Findings are mapped to `${operation} ${path} ${text}`, de-duplicated, sorted by the existing ledger order (path, then text; same as `sort` of the existing file is not required by any rule, only stable output). Only findings of level `3` (ERR) are listed, because the CI step uses `--fail-on ERR`. Exit codes follow D1 of EP-67: `0` when nothing is left to accept, `2` when lines were printed (so the command can be used as a check), `3` when oasdiff did not run. `INDOORO_OASDIFF_CMD` works as for the normal run; the stub prints JSON for the tests. The command never edits the ledger: choosing the reason, date and PR is the reviewer's job, which is the point of a ledger.

Alternative: write straight into the ledger. Rejected: it would make "run the command until green" an acceptance, defeating R2/R3 (a human must read the reason).

### D3. Who accepts

The ledger is an agreement that a consumer-visible contract growth is fine. In this repository it is a normal reviewed file change, so the cloud agent may write the block, but the tasks list a `(Mensch: ...)` task: a human confirms in the pull request that no reader other than admin-ui exists and that the block text is right. The routine never ticks it. The change is not `blocked-team`: everything else is implementable and testable in the cloud, and the human step only blocks the tick of that one task and the final merge to `main`, not the implementation.

### D4. Enum policy for `ApiErrorResponse.code`: ledger plus tooling now, extensibility as a team question

Question from the planning request: should the ledger rule also cover EP-50's closed enum? Answer: it already does, by construction, because oasdiff raises one finding per operation and status, and the ledger is the only mechanism that lets them pass. The problem is the volume, not a missing rule. What this change does about it: D2 (suggest output) plus a documented procedure: one block per added code (or per release of several), reason "error code `X` added to the append-only `ApiErrorResponse.code` enum (EP-50)", entries from `--suggest-ledger`. The append-only wording in the schema description stays the compatibility promise to clients.

Alternative that removes the volume entirely: `x-extensible-enum` on `ApiErrorResponse.code` (and `ReadinessFinding.code`). Verified to silence oasdiff. Not chosen now because: (1) the generated TypeScript type of `code` becomes `string` (admin-ui `client.ts` mapping and its tests lose exhaustive checking), (2) `contract:mobile` export and types become stale and change a file the iOS contract tests read, (3) `error-envelope.test.mjs` reads `enum` to pin the list against `ApiErrorCode.java`, (4) it is a policy decision about client robustness (a client must treat unknown codes as generic), which the team has to take. Recorded as open question 2.

### D5. Where the enum additions are named in the ledger text

Entry text stays as oasdiff prints it. R3 compares by text; a changed message wording in a newer oasdiff image is a review point when the digest is bumped (same as EP-67).

## Data shapes

oasdiff JSON finding (used fields): `{ "id": string, "text": string, "level": 1 | 2 | 3, "operation": "GET", "path": "/api/...", ... }`. Ledger line: `${operation} ${path} ${text}`. Marker: `# @accepted YYYY-MM-DD (PR|issue) #N: reason`.

`suggestLedger(findings) -> string[]` (pure, exported from `scripts/contract/check-breaking.mjs` or a small `ledger-suggest.mjs` module): filters `level === 3`, maps, sorts with plain code-unit comparison, removes duplicates.

## Error cases

- oasdiff prints something that is not JSON (an error text): exit `3`, "oasdiff output was not JSON", the first 200 characters of the output.
- Docker missing: exit `3` as for the normal run.
- `--suggest-ledger` together with `--static-only`: usage error, exit `3`.
- A static rule error still prints first and does not suppress the suggestion; the final exit is `1` if a static error exists and nothing else failed (same precedence as the normal run: oasdiff not run is `3`, static failure `1`, findings `2`).

## Risks / Trade-offs

- The seven lines are only valid for the pinned image; a new digest may word the message differently and make the block stale. The first CI run after a digest bump shows it; `--suggest-ledger` regenerates it.
- A ledger block names PR #289 although the acceptance is dated later. Acceptable and normal: the marker states which change the entries belong to.
- Accepting an enum growth does not tell old clients how to behave. For admin-ui this is verified: `admin-ui/src/api/readiness.ts` validates `code` only as a string (line 91) and keeps it as `string` (line 132), and `ReadinessPage.tsx` renders every finding from its server `message`; codes only select groups (`REACHABILITY_CODES`, `BEACON_CONSISTENCY_CODES` in `admin-ui/src/readiness.ts`). An unknown code therefore shows up under the "other" lists with its server text. Not verified: the legacy admin scripts `admin/core.js` and `admin/app.js`.
- After the release to `main`, the block is obsolete (entries no longer reported). Nobody is assigned to remove it (EP-67 open question 4 stays open).

## Migration

1. Tests and `--suggest-ledger` first (tasks group 1 and 2); they work without the new block.
2. Add the block (group 3), then `npm run contract:breaking -- --base-ref origin/main` exits `0` (Docker) and `contract:breaking:static -- --base-ref origin/eng/integration` exits `0`.
3. Human confirmation of the acceptance in the pull request (task 3.4).
4. Rollback: delete the block. The release PR then fails the `contract` job again.

## Open questions for the team

1. Which reference should the marker carry: PR #289 (the introducing change, proposed) or a tracking issue for the release PR to `main`?
2. Should error and finding code enums be declared `x-extensible-enum` (silences oasdiff for future codes, costs exhaustive generated types, needs a client rule "unknown code means generic")? Until decided, additions go through the ledger.
3. Do the legacy admin scripts (`admin/core.js`, `admin/app.js`) cope with an unknown readiness code? Not verified in this plan; part of the human check in task 3.4.
4. Obsolete blocks after the release: who removes them (EP-67 open question 4)?
