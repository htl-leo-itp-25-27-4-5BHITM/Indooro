## 0. Preconditions

- [ ] 0.1 Check the starting state: `cd backend/indooro_server && ./mvnw -B test -Dtest='MobileUpsellResourceTest,MobileRateLimitFilterTest,MobileRateLimitResourceTest,DataRetentionServiceTest'` passes (Docker needed for dev services); `ls backend/indooro_server/src/main/resources/db/migration | sort -V | tail -3` (take the next free Flyway number; `V20__store_released.sql` was the latest at writing, TD-7).
- [ ] 0.2 Check `backlog.yaml`: `TD-13` is answered (status of this change is not `blocked-team`). Check that `optimize-shopping-route-order` (EP-38) is merged or not editing `MobileRateLimitFilter.java` at the same time (lane `backend-shopper`, one writing change at a time); rebase on it if it merged.
- [ ] 0.3 Check that nobody else changes `openspec/specs/shared-api/openapi.yaml` (rule "one contract change at a time"); `git log --oneline origin/eng/integration -- openspec/specs/shared-api/openapi.yaml | head`.
- [ ] 0.4 Create branch `eng/add-shopping-list-sync-api` from `eng/integration`; commit small, push often.

## 1. Tests first

- [ ] 1.1 Write failing unit tests `backend/indooro_server/src/test/java/at/htl/service/shoppinglist/ShoppingListMergePlannerTest.java` for every rule of design decision 3: insert of a new item; field patch with and without `changed`; different fields merge without conflict; same field `FIELD_OVERRIDDEN` with `serverValue`; edit of a tombstone `ITEM_DELETED`; delete of an edited item `EDITED_BY_OTHER_DELETED`; delete of unknown id is a no-op; rename and `NAME_OVERRIDDEN`; no change keeps the revision (idempotent retry); unknown name in `changed` is rejected; limits (200 live items, 400 rows, 100 operations); permutation test: two non-conflicting pushes in either order give an equal final state.
- [ ] 1.2 Write failing `ListTokensTest` (`.../service/shoppinglist/ListTokensTest.java`): token has 43 base64url characters, 1000 tokens are unique, hash is 64 hex characters, `matches(token, hash)` is true only for the right token.
- [ ] 1.3 Write failing `MobileShoppingListResourceTest` (`backend/indooro_server/src/test/java/at/htl/resource/mobile/`, `@QuarkusTest`, style of `MobileUpsellResourceTest`) with one test per scenario of `specs/shopping-list-sync/spec.md` (create, 409, 404 equality, 401, push, concurrent fields, retry idempotence, 400 unknown field, 422 too large, conflicts, delta, snapshot after floor, `since` in the future, rotation, delete, feature switch off). A test also asserts that the response bodies and the `error_logs` rows of a failed request contain neither the token nor the token hash.
- [ ] 1.4 Extend `MobileRateLimitFilterTest` (routeGroup for the new paths, including `/api/v1/mobile/...`, and null for GET-only paths) and `MobileRateLimitResourceTest` (tight profile: third create gives 429 with `Retry-After`).
- [ ] 1.5 Write failing tests for the two retention steps in `DataRetentionServiceTest` and `DataRetentionJobTest` (fixed `Instant`s: idle 91 days purged, read-alive list kept, tombstone purge raises `tombstone_floor`, one failing step does not stop the others).

## 2. Database

- [ ] 2.1 Add `backend/indooro_server/src/main/resources/db/migration/V<next>__shopping_list_sync.sql` with the tables, checks, unique constraint and index of design decision 2.
- [ ] 2.2 Add `ShoppingListEntity` and `ShoppingListItemEntity` in `backend/indooro_server/src/main/java/at/htl/admin/entity/` (extend `AuditableEntity`, public fields like `UpsellEventEntity`) and repositories `ShoppingListRepository`, `ShoppingListItemRepository` in `.../admin/repository/` (lock query `PESSIMISTIC_WRITE` by list id; delta query `revision > :since`; live count).
- [ ] 2.3 Run `./mvnw -B test -Dtest='ShoppingListRepositoryTest'` (small test that Flyway applies and the unique and check constraints hold).

## 3. Merge logic and service

- [ ] 3.1 Implement `ListTokens` (`SecureRandom`, base64url without padding, SHA-256 hex, `MessageDigest.isEqual`) in `backend/indooro_server/src/main/java/at/htl/service/shoppinglist/`.
- [ ] 3.2 Implement the pure `ShoppingListMergePlanner` (input: current list state as plain records, request, new revision; output: new state, changed item ids, conflicts; no CDI, no I/O) until 1.1 is green.
- [ ] 3.3 Implement `ShoppingListSyncService` (create with capacity check and token, read with `since` and the 24 hour `last_access_at` rule, push in one transaction with the row lock, rotate, delete, feature switch `indooro.shopping-lists.enabled`) and `ShoppingListSyncDtos` with Bean Validation annotations for every limit of design decision 5.
- [ ] 3.4 Add `MobileShoppingListResource` (`@PermitAll`, `@Path("/api/mobile/shopping-lists")`, `@Tag(name = "mobile-shopping-lists")`, operation ids `createShoppingList`, `getShoppingList`, `pushShoppingListChanges`, `rotateShoppingListToken`, `deleteShoppingList`); read the header `X-Indooro-List-Token` with `@HeaderParam`; never log the header or the body.
- [ ] 3.5 Add the config keys with defaults to `backend/indooro_server/src/main/resources/application.properties`: `indooro.shopping-lists.enabled`, `indooro.shopping-lists.max-lists`, `indooro.retention.shopping-list-idle-days`, `indooro.retention.shopping-list-tombstone-days`, and the four `indooro.ratelimit.shopping-list-*` keys.
- [ ] 3.6 Run `./mvnw -B test -Dtest='ShoppingListMergePlannerTest,ListTokensTest,MobileShoppingListResourceTest'` until green.

## 4. Rate limit and retention

- [ ] 4.1 Edit `backend/indooro_server/src/main/java/at/htl/config/MobileRateLimitFilter.java`: constants `SHOPPING_LIST_CREATE`, `SHOPPING_LIST_SYNC`, two policies, `routeGroup` entries for `POST /api/mobile/shopping-lists` (exact) and for paths matching `/api/mobile/shopping-lists/{uuid}/changes` and `/token`; update the class comment. Do not change the existing groups.
- [ ] 4.2 Edit `DataRetentionService` (`purgeIdleShoppingLists(Instant now, int days)`, `purgeShoppingListTombstones(Instant now, int days)` which also raises `tombstone_floor`) and `DataRetentionJob` (two more isolated steps with the config keys of 3.5).
- [ ] 4.3 Run `./mvnw -B test -Dtest='MobileRateLimitFilterTest,MobileRateLimitResourceTest,DataRetentionServiceTest,DataRetentionJobTest'`.

## 5. Contract

- [ ] 5.1 Add the five operations, the tag `mobile-shopping-lists` and the schemas to `openspec/specs/shared-api/openapi.yaml` with `x-indooro-access: public` and `x-indooro-consumers: [api-tests]`; declare the header parameter `X-Indooro-List-Token` and the responses 400, 401, 404, 409, 422, 429, 503. Append `LIST_TOO_LARGE` to `ApiErrorCode.java`, to the `ApiErrorResponse.code` enum and to the pinned list in `scripts/contract/error-envelope.test.mjs`.
- [ ] 5.2 Run `npm run contract:check` from the repository root (lint, types, mobile export check, parity with the backend OpenAPI) and fix drift. `npm run contract:mobile` only if an operation carries consumer `ios` (it does not in this change, so the generated mobile file must stay unchanged).
- [ ] 5.3 Add `api-tests/httpyac/07-shopping-lists.http` (create, push, read, delete) in the style of `06-upsell.http`; run `npm run contract:test`.

## 6. Documentation

- [ ] 6.1 Add a short section "Server copy of shopping lists" to the backend docs where the mobile API is described (find it with `grep -rn "api/mobile/upsell" docs/ backend/indooro_server/README.md`), with the data inventory of design decision 6 and the retention keys.
- [ ] 6.2 (Mensch: Team) Answer open questions 1 to 5 of `design.md` and record the answers there; privacy notice text is the team's task.

## 7. Final verification

- [ ] 7.1 `cd backend/indooro_server && ./mvnw -B verify` passes.
- [ ] 7.2 `npm run contract:check` and `npm run contract:test` pass; `git diff --stat -- api/openapi/indooro-mobile.yaml` is empty.
- [ ] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate --all --strict` passes.
- [ ] 7.4 Review the diff against `specs/shopping-list-sync/spec.md`: every scenario has a test; `git grep -n "X-Indooro-List-Token" backend/indooro_server/src/main` shows no logging of the header.
