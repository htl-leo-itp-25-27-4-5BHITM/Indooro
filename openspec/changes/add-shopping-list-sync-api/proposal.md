## Why

Shopping lists exist only on the device. The iOS app keeps them in `lists.json` (`ShoppingListSnapshot`, schema v2, `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroPersistence/ShoppingListSnapshot.swift`; models `ShoppingList` and `ShoppingListItem` in `IndooroModels/ShoppingModels.swift`) and moves them between devices only as a `.indoorolist` file (`ShoppingTransferModels.swift`, `ShoppingTransferService.swift`). That file is a snapshot: two people who edit the same list, or one person with phone and iPad, have no way to merge changes. The backend has no list endpoint at all: a search of `backend/indooro_server/src/main` finds shopping lists only in the upsell code (`UpsellSuggestionService`, which receives a local list id and product ids and stores nothing about the list). The queue row asked to "check what exists first": nothing exists, so the idea is not dropped.

The specifications fence this area on purpose and ask for exactly what this change delivers:

- `openspec/specs/mobile-shopping-lists/spec.md`, requirement "Shared backend shopping lists are future scope": a future change "defines customer identity, synchronization, conflict handling, and privacy boundaries" before implementation.
- `openspec/specs/project-overview/spec.md` ("Multi-product backend shopping lists are requested") requires such a change to document itself as an MVP expansion; `recipe-catalog-shopping` and `mobile-store-detection` repeat that the MVP has no server-side customer identity.
- `openspec/specs/ios-backend-integration/spec.md` (upsell plan request) states that requests carry no customer or device identity; this must stay true.

No architecture decision (AD-1 to AD-12) concerns lists or customers, so nothing contradicts a decision. The product question (do we want server-side customer data at all) is a team decision, recorded as `TD-13`; the planned design is the smallest one that answers the four questions of the spec without creating customer accounts.

## What Changes

- New capability `shopping-list-sync`: an optional, opt-in server copy of one shopping list, reachable only with a random per-list access token (capability model, no account, no device id, no IP stored). Local lists stay the source of truth and keep working offline and without the server.
- Endpoints under `/api/mobile/shopping-lists` (public path like all of `/api/mobile/*`, authorised by the list token header `X-Indooro-List-Token`): create (token returned once), read as snapshot or delta (`since`), push changes, rotate token, delete. Contract in `openspec/specs/shared-api/openapi.yaml`.
- A fixed, documented conflict rule: server-assigned list revisions, patch-style pushes, per field "later push wins" for `quantity`, `note`, `sortOrder`, `status` and the list name, "delete wins over edit", union for additions, tombstones, and a `conflicts` list in every push response so the app can tell the user what was overridden. Retried pushes are idempotent.
- Privacy boundary: stored are only the list (name, items as in the iOS model) and a SHA-256 hash of the token; no device or customer identity, no position, no IP, no request-body logging; limits per list; retention job deletes lists idle for 90 days and purges tombstones after 30 days; the owner can delete a list at any time.
- Flyway migration `V<next>__shopping_list_sync.sql` (next free number at merge time) with two tables; `DataRetentionService` and `DataRetentionJob` get two purge steps; `MobileRateLimitFilter` gets two groups.
- This change is backend and contract only. The iOS client (opt-in switch, sync engine, sharing the token in a QR code or link) is a separate Swift-lane change that needs its own idea in the queue; this change does not touch Swift code.

## Capabilities

### New Capabilities

- `shopping-list-sync`: optional server copy of a shopping list with token access, revisioned delta sync, conflict rule, limits and retention.

### Modified Capabilities

- `mobile-shopping-lists`: the requirement "Shared backend shopping lists are future scope" is replaced by one that states the boundary after this change (local lists remain the default and the source of truth; server copy is opt-in and defined in `shopping-list-sync`).

## Impact

- Backend, new files in `backend/indooro_server/src/main/java/at/htl/`: `admin/entity/ShoppingListEntity.java`, `admin/entity/ShoppingListItemEntity.java`, `admin/repository/ShoppingListRepository.java`, `admin/repository/ShoppingListItemRepository.java`, `admin/dto/ShoppingListSyncDtos.java`, `service/shoppinglist/ShoppingListMergePlanner.java` (pure merge logic, no CDI, no I/O), `service/shoppinglist/ShoppingListSyncService.java`, `service/shoppinglist/ListTokens.java` (generation, hashing, constant-time compare), `resource/mobile/MobileShoppingListResource.java`; `src/main/resources/db/migration/V<next>__shopping_list_sync.sql`; tests under `src/test/java/at/htl/service/shoppinglist/` and `src/test/java/at/htl/resource/mobile/`.
- Backend, edited: `config/MobileRateLimitFilter.java` (two groups, `MobileRateLimitFilterTest`, `MobileRateLimitResourceTest` profile), `admin/service/DataRetentionService.java` and `DataRetentionJob.java` (two steps and their tests), `src/main/resources/application.properties` (retention and limit keys).
- API: five operations in `openspec/specs/shared-api/openapi.yaml` (create, get, push changes, rotate token, delete), regenerated `api/openapi/indooro-mobile.yaml` by `npm run contract:mobile` once an operation carries consumer `ios`; additive, `api/openapi/oasdiff-accepted-breaking.txt` untouched. Optional httpyac file `api-tests/httpyac/07-shopping-lists.http`.
- Migrations: one Flyway file, next free number at merge time (TD-7). Dependencies: no new library (`java.security.SecureRandom`, `MessageDigest`).
- Dependencies by EP id: none hard. Soft EP-38 (`optimize-shopping-route-order`, same lane and same file `MobileRateLimitFilter.java`; whichever merges second rebases), soft EP-47 (retention and data inventory: this change adds its two purge periods and a data-inventory paragraph in `design.md`, EP-47 may later centralise them), soft EP-50 (error model: this change uses the existing `ApiErrorResponse`), soft EP-21 (stable product keys: list items carry the integer `productId` as the iOS model does).
- Shared files that can conflict: `MobileRateLimitFilter.java` (EP-38, EP-47, EP-51), `DataRetentionJob.java` (EP-47), `openapi.yaml` and generated contract (rule "one contract change at a time, whatever the lane"), `application.properties`, Flyway numbering (TD-7). Lane `backend-shopper` (already defined in `backlog.yaml`).
- Cloud class 1 (Java unit and Quarkus resource tests on Linux; `mvn -B verify` needs Docker for dev services). Estimated 800 to 950 changed lines including tests.
- Blocked by team decision `TD-13` (status `blocked-team`): storing customer-created list content on the server is new scope under `project-overview` and has privacy consequences; the routine must not decide it.
- NOT in this change: customer accounts, login, Sign in with Apple, e-mail or phone identity; any Swift or iOS change (sync engine, UI, QR sharing, migration of `.indoorolist`); customer web; push notifications or live updates (clients poll); real-time collaborative editing semantics beyond the field rule; sharing with read-only rights; price or availability updates of items (EP-44, EP-45); route order on the server (EP-38); analytics on lists (EP-46); legal wording of a privacy notice (team task); Android.
