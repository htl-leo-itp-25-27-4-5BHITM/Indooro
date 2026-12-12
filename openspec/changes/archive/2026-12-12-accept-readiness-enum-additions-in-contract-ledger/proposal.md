## Why

`npm run contract:breaking -- --base-ref origin/main` (EP-67, merged) exits `2` on `eng/integration` with seven errors, all `response-property-enum-value-added` on `GET /api/stores/{storeId}/readiness` (`findings/items/code`, status `200`): `AISLE_TOO_NARROW`, `CHECKOUT_NOT_CONNECTED`, `ENTRANCE_NOT_CONNECTED`, `REACHABILITY_NOT_COMPUTED`, `SHELF_ACCESS_BLOCKED`, `SHELF_UNREACHABLE`, `WALKABLE_DISCONNECTED`. Verified in this worktree with the pinned oasdiff image; `git log -S` puts the codes in commit `3c3ca13f` of PR #289 (EP-12 `add-layout-reachability-validation`, merged into `eng/integration`). Neither `main` nor the ledger `api/openapi/oasdiff-accepted-breaking.txt` knows them. The `contract` job of `.github/workflows/ci.yaml` runs only for pull requests to `main`, so the first run is the release PR from `eng/integration` to `main`, and it would fail there (PR #362 "Found, not fixed"; `docs/engineering/routine/HUMAN-TODO.md` line 31).

Two further facts from the same check decide the size of this change:

- **The `info.version` question (R6) is already settled.** `info.version` is `"2026.12.06"` on `eng/integration` and `"2026.10.12"` on `main`; `npm run contract:breaking:static -- --base-ref origin/main` prints `static rules: ok (0 errors, 0 warnings)`. The HUMAN-TODO line that still asks for the bump is out of date. This change records that and changes nothing in the version.
- **The same failure will come back with a much larger fan-out.** EP-50 (`unify-api-error-model`, merged) made `ApiErrorResponse.code` a closed append-only enum of 16 codes (`openspec/specs/shared-api/openapi.yaml`, schema `ApiErrorResponse`, property `code`; `ApiErrorCode.java`). The schema is referenced by the error responses of every operation. A scratch run that appends one code to that enum gives **270 oasdiff errors on 111 operations** (`GET /api/admin/access-assignments` status `400`, `403`, ...). A ledger block with 270 hand-typed lines for one new error code is not realistic. Today the release PR is not affected, because `main` has no `code` property at all (a new optional-looking response property is not a finding), but the first code added after the release is.

## What Changes

- Add a ledger block to `api/openapi/oasdiff-accepted-breaking.txt` with the seven readiness entries (text exactly as oasdiff words them), below a new marker `# @accepted <date> PR #289: seven readiness finding codes for reachability validation added to the response enum`. The block is new, so the closed-block rule R3 of EP-67 holds. After it, `npm run contract:breaking -- --base-ref origin/main` exits `0` (verified in a scratch run with the same seven lines).
- Add `--suggest-ledger` to `scripts/contract/check-breaking.mjs` (and `npm run contract:breaking:suggest`): runs the same oasdiff comparison with `--format json` and the current ledger, and prints the findings that are not accepted yet as ledger lines (`METHOD path text`, sorted, unique) under a ready-to-edit marker template. It writes nothing and decides nothing; the author reviews the lines and commits them. This is what makes a 270-line acceptance a one-minute task and keeps entry text byte-identical to what oasdiff expects.
- Document the acceptance procedure and the enum policy in the ledger header and in `design.md`: who may accept (see "Team decision" in `design.md`), the marker must name the PR that introduced the change, `ApiErrorResponse.code` additions are accepted in one block with a reason, obsolete blocks are removed once `main` contains the change.
- Correct nothing else: no contract content, no generated types, no CI trigger.

## Capabilities

### New Capabilities

- None.

### Modified Capabilities

- `contract-compatibility`: ADDS requirements (recording an acceptance, suggestion output, enum additions policy). The capability is created by EP-67 `add-contract-compatibility-check`, which is merged but not archived, so `openspec/specs/` does not contain it yet; this change therefore uses only ADDED requirements with new names and does not copy or edit EP-67 text, so archive order does not matter.

## Impact

- Files: `api/openapi/oasdiff-accepted-breaking.txt` (header comment, one new block of 7 entries; the 74 existing entries stay byte-identical), `scripts/contract/check-breaking.mjs` (one option, one function), `scripts/contract/check-breaking.test.mjs` (new cases), `scripts/contract/fixtures/compat/` (a JSON findings fixture), `package.json` (one script `contract:breaking:suggest`).
- API, database, Flyway, generated types, `openspec/specs/shared-api/openapi.yaml`: unchanged. `ci.yaml`: unchanged.
- Dependencies by EP id: hard EP-67 (merged, provides the ledger rules and the CLI). Soft EP-50 (merged; its enum is the reason for `--suggest-ledger`). Soft EP-92 `make-backend-tests-port-safe` (lane `ci`, no shared file).
- Lane `contract`: one change at a time. Files `api/openapi/**` and `scripts/contract/**` belong to it; do not start while another change with `lane: contract` is `in-progress`.
- Shared files that can conflict: `api/openapi/oasdiff-accepted-breaking.txt` (every later contract-touching change adds a block; they add a new block, so conflicts are limited to the file end), `package.json` scripts.
- New dependencies: none.
- Cloud class: 1. Static rules and the suggest output run on Linux with a stub (`INDOORO_OASDIFF_CMD`); the real container run needs Docker (it worked in the planning session, tagged `(Lokal: Docker)` for the implementer anyway). The acceptance itself is a human decision, tagged `(Mensch: …)`.
- Not in this change: marking the enums `x-extensible-enum` (alternative with side effects, see `design.md` D4 and open question 2), the CI trigger for `eng/integration` (EP-67 open question 3), a stale-block report, Sunset enforcement, any edit of `HUMAN-TODO.md` (owned by the orchestrator), the Swift or admin-ui handling of unknown codes.
