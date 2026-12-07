## 0. Preconditions

- [x] 0.1 PR #521 (EP-123) is merged into `eng/integration`: `git log origin/eng/integration --oneline | grep -i "problem-envelope-for-admin-bulk"` prints a commit. If not, stop.
- [x] 0.2 The defects still exist: `grep -n 'Map.of("error"\|SERVICE_UNAVAILABLE).entity' backend/indooro_server/src/main/java/at/htl/resource/admin/AdminProductAvailabilityResource.java` prints two lines. If one is fixed, drop its tasks and say so in the PR.
- [x] 0.3 Contract lane: in `docs/engineering/backlog.yaml` no change that edits `openspec/specs/shared-api/openapi.yaml`, `api/openapi/**` or the generated types is `in-progress`; lane `backend-platform` has no other `in-progress` change. Otherwise wait.
- [x] 0.4 Branch `eng/return-problem-envelope-for-availability-bulk-errors` from `eng/integration`. Start state: `cd backend/indooro_server && ./mvnw -B test -Dtest='AdminProductAvailabilityResourceTest,ApiErrorEnvelopeContractTest,ApiErrorShapeTest'` and at the repo root `npm ci --no-audit --no-fund && npm run contract:check`. All pass. Cloud (2026-12-07 resume): branch exists and is merged with `origin/eng/integration`; `backlog.yaml` shows no other `in-progress` change that edits the contract files (checked EP-117, EP-84, EP-147, EP-152: none names `openapi.yaml`/`api/openapi`) and EP-128 is the only `in-progress` `backend-platform` change. Deviation: the start-state run before the first commit was not recorded by the earlier session and cannot be reproduced; the full `./mvnw -B verify` and `contract:*` runs on the merged head (4.1, 3.3) replace it.

## 1. Tests first

- [x] 1.1 `backend/indooro_server/src/test/java/at/htl/resource/admin/AdminProductAvailabilityResourceTest.java`: extend `openSearchDownAnswers503WithUnknownRows` and `lookupFailureAnswers503` with `code` equals `SERVICE_UNAVAILABLE`, `correlationId` not null, `title` equals `Dienst nicht erreichbar`, `instance` equals `/api/admin/products/availability`. Add `transportFailureHonoursProblemJsonAccept` (with and without the `Accept` header).
- [x] 1.2 Extend `requestLimitsAndMissingStoreAreRefused`: missing store gives `code` `STORE_REQUIRED`, `[]`, 501 items and an unknown store give `code` `BAD_REQUEST`, all with `status` 400 and `path`. The unknown-store case needs a new stub, because `storeResolver` is an `@InjectMock`: `when(storeResolver.require(isNull(), eq("NOPE"))).thenThrow(new CatalogStoreResolver.CatalogStoreException(CatalogStoreResolver.UNKNOWN_STORE))`, then post with `storeCode=NOPE`. Keep the existing `error` assertions.
- [x] 1.3 Run the class: the new assertions are red because the bodies have no `code` (show the output).

## 2. Implementation

- [x] 2.1 `AdminProductAvailabilityResource.setAvailability`: in `catch (IOException)` replace the `return Response.status(...)` by `throw new CatalogBulkWriteException(CatalogBulkResult.fromRows(rows), exception);` (import `at.htl.resource.CatalogBulkWriteException`).
- [x] 2.2 Replace the four `return error(...)` by `throw new ApiException(ApiErrorCode.STORE_REQUIRED | BAD_REQUEST, <same text>, Response.Status.BAD_REQUEST)`; delete the private `error` method and any unused import (`Map`, `MediaType` only if unused).
- [x] 2.3 Run the class again: green.

## 3. Contract

- [x] 3.1 `openspec/specs/shared-api/openapi.yaml`: the 503 of `setAdminProductAvailability` gets schema `CatalogBulkError`; keep its description. Raise `info.version` above the base value: after EP-123 the base is `2026.12.07`, so `2026.12.07.1` (`parseRevision` in `scripts/contract/compat-rules.mjs` accepts `YYYY.MM.DD` and `YYYY.MM.DD.N` and compares as a tuple; a lower or equal value with a changed contract is an R6 error in strict mode). If the base value differs at start, take base plus `.N+1`.
- [x] 3.2 `npm run contract:types` and `npm run contract:mobile`; commit the regenerated files; then `npm run contract:types:check` and `npm run contract:mobile:check`.
- [x] 3.3 `npm run contract:parity` (no new difference, `parity-known-diffs.json` unchanged) and `npm run contract:lint`, `npm run contract:test`.
- [x] 3.4 `npm run contract:breaking -- --base-ref origin/eng/integration` (needs Docker; without a daemon use `contract:breaking:static` and tag the oasdiff run `(Mensch: Docker/CI: oasdiff)`). Expected: no finding. If one appears, `npm run contract:breaking:suggest` and add one new `# @accepted` block to `api/openapi/oasdiff-accepted-breaking.txt`. Cloud (Docker available): oasdiff v1.33.0 ran, exit 0, 0 errors, 7 warnings (503 body of `POST /api/admin/products/availability`: allOf comparison, `CatalogBulkError` still carries all members of `CatalogBulkResult`).

## 4. Verification

- [x] 4.1 `cd backend/indooro_server && ./mvnw -B verify`: no new failures; quote the test counts. Cloud: BUILD SUCCESS, 1938 tests, 0 failures, 0 errors, 45 skipped (surefire), 11 integration tests (failsafe) 0 failures; `AdminProductAvailabilityResourceTest` 17 run, 0 failed. Run with Postgres 16 and OpenSearch 2.9.0 containers as in `ci.yaml`. A first run without them gave 33 start errors (`Connection to localhost:5432 refused`), not a code failure. Local closeout (2026-12-07, macOS): a second `mvn -B verify` could not use Postgres/OpenSearch because the Docker daemon on this Mac was hung and the disk was full (2 GB free); it ended with 36 infrastructure errors only (`Connection to localhost:5432 refused`, `No space left on device`) and no assertion failure, so it is not counted as proof. Proof for the merged head `dfba8fc2` is CI `backend-test` (pass, 10m10s, run 47772753413).
- [x] 4.2 `cd admin-ui && npm ci --no-audit --no-fund && npm test && npm run typecheck`. Cloud: 664 tests pass, 0 fail; `tsc --noEmit` clean. Local closeout on the merged head: `npm ci && npm test` 676 pass, 0 fail; `npm run lint`, `typecheck`, `build`, `check:bundle` exit 0.
- [x] 4.3 `git diff --stat origin/eng/integration...HEAD` shows only the files named in the proposal Impact.
- [x] 4.4 `npx -y @fission-ai/openspec@1.3.1 validate return-problem-envelope-for-availability-bulk-errors --strict` and `npx -y @fission-ai/openspec@1.3.1 validate --all --strict`.

## 5. Handoff

- [x] 5.1 PR description: shared gates, output of 3.3 and 3.4, open question 1 of design.md. Done in the PR body (local closeout 2026-12-07).
