## Context

Facts verified in the code base:

- `ShoppingList` (`id: UUID`, `name`, `items`, `createdAt`, `updatedAt`, `isArchived`) and `ShoppingListItem` (`id: UUID`, `productID: Int?`, `name`, `price`, `layoutCode`, `quantity`, `note`, `sortOrder: Int?`, `status`, `addedAt`, `updatedAt`, recipe fields, `addedFromUpsell`) are in `IndooroModels/ShoppingModels.swift`. `id`, `productID` and `addedAt` of an item are `let`; the only initialisers are from a `Product`, from a free ingredient, from a `ShoppingTransferItem` (all create a new UUID) and `Decodable`. An item with a given server id can therefore only be created inside `IndooroModels` (design D9).
- `ShoppingListManager` (`indooroApp/Managers/ShoppingListManager.swift`, `@MainActor`, `ObservableObject`) mutates through `mutateList(id:_:)`, then `persist()` increments `revision` and queues `ShoppingListRepository.setLists(_:selectedListID:generation:)` (debounced 300 ms, file `lists.json`, backup `lists.json.bak`). The app already sets `ShoppingListItem.updatedAt` on every item mutation. Local rules the sync must not break: no duplicate open product with the same layout code on add, reorder rewrites `sortOrder` of all open items (EP-43 open question 3), the last list cannot be deleted.
- `IndooroNetworking` (Apple only): `Endpoint` (path, method `get`/`post`, query, body, timeout, retry), `APIClient` (actor, retries only `GET`, maps non-2xx to `APIError.http(status:message:)`, decodes `EmptyResponse` without looking at the body), `AuthorizationProvider` (sets `Authorization`; `nil` in all builds). `urlRequest(environment:)` sets only `Accept` and `Content-Type`.
- `IndooroKit/Package.swift`: `coreOnly` is true on Linux and builds `IndooroModels`, `IndooroNavigation`, `IndooroNavigationTestKit`, `IndooroTestSupport`, `IndooroUpsell` and their tests; the Linux CI job requires at least 200 executed tests (`swift-linux.yaml`), so adding a target only increases the count.
- The app opens `.indoorolist` files via `onOpenURL` (`indooroApp/App/AppRouter.swift` and `ContentView.swift`); `Info.plist` declares a document type and an exported UTI but no URL scheme.

The server half, as specified by EP-43 (`openspec/changes/add-shopping-list-sync-api/design.md`, not yet implemented): token per list (`X-Indooro-List-Token`), `POST /api/mobile/shopping-lists` (create, token once), `GET .../{listId}?since=N` (snapshot or delta), `POST .../{listId}/changes` (patch push with `baseRevision`, `name`, `upserts` with `changed`, `deletes`, at most 100 operations), `POST .../{listId}/token` (rotate), `DELETE .../{listId}`; fixed conflict rule (arrival order, per field later push wins for `quantity`, `note`, `sortOrder`, `status` and the list name, delete wins, additions unioned, `conflicts` in every push response, idempotent retries); limits (200 live items, 400 rows, 100 operations, name 80, item name 180, note 200, quantity 1 to 999, price 0 to 100000, layout code 60, recipe name 150); rate limit group `shopping-list-sync` (default 120 per 600 s per client key), idle purge after 90 days. This change copies those numbers into one file `ListSyncLimits` marked provisional; group 0 of `tasks.md` re-checks them against the merged EP-43 code.

## Goals / Non-Goals

Goals:

- Sync one list at a time, only after explicit opt-in per list, with the app staying fully usable offline and without the server (local-first, `lists.json` unchanged).
- All decision logic (diff, merge, conflict notices, schedule, share link) is pure, deterministic and tested on Linux with an in-memory fake server (AD-7). Apple-only code is limited to I/O adapters and views.
- No edit made by the user is lost silently: either it reaches the server, or a German notice names what was overridden, or the user is told that sync is paused.
- The token is a secret: Keychain, never in files, logs, paths or queries.

Non-goals: see "NOT in this change" in `proposal.md`. Also: arithmetic merge of quantities, editing immutable item fields (name, price, layout code) after creation, background fetch, a conflict resolution screen (notices are informational; EP-43 decided "later push wins").

## Decisions

### D1. Separate target `IndooroListSync` (portable) and `IndooroListSyncClient` (Apple)

Alternatives: put the code into `IndooroModels` (portable, but mixes sync with plain data types), into `IndooroPersistence` (Apple only: untestable in the cloud, violates AD-7 spirit), or into the app target (untestable without Xcode). Chosen: `IndooroListSync` depends on `IndooroModels` only, Foundation only (no `URLSession`, no `Security`, no `os.Logger`; `FoundationNetworking` is not needed). `IndooroListSyncClient` (Apple only, in `appleTargets`) depends on `IndooroListSync`, `IndooroNetworking`, `IndooroPersistence`. The portable target uses Swift language mode 6 (tools version 6.0, like `IndooroModels`); all engine state is held in an `actor` so there are no data races.

### D2. Link table: local list id and remote list id are separate

`ListSyncState` (file `list-sync.json`, `schemaVersion` 1) holds `links: [ListSyncLink]`. A link has `localListID`, `remoteListID`, `serverRevision`, `baseName`, `baseItems: [UUID: ItemBase]`, `status`, `lastSyncAt`. Reason for two ids: EP-43 answers 409 for an existing list id and returns the token only once. If the create response is lost, the client cannot recover the token for that id; with a separate remote id the retry simply uses a new `UUID()`, and the orphan expires by the server's idle purge. A joining device creates a new local list (new local id) linked to the remote id, and a device that joins a list it already has (same `remoteListID`) only updates the token. Item ids are the same locally and remotely (EP-43: client UUIDs, unique per list), so no item id mapping exists.

`ItemBase` holds the server-known values of the four mutable fields (`quantity`, `note`, `sortOrder`, `status`) in wire form (trimmed, clamped). The base is "what the server had when this device last applied a response". Everything the app needs to decide what to push is `localList` against `base`.

### D3. Wire types are hand-written, not generated

`ListSyncWire.swift` has `Codable` structs matching EP-43 decision 3 (`CreateListRequest/Response`, `PushRequest` with `baseRevision`, optional `name`, `upserts` (`WireItem` plus `changed: [String]?`), `deletes`; `ListResponse` with `revision`, `name`, `snapshot`, `items` (live or tombstone), `conflicts`). Reasons: the portable target cannot use the OpenAPI generator (Apple only, `coreOnly`), and the generated types exist only after the operations carry consumer `ios` (EP-43 decision 7). Drift risk is covered by a task in group 6 (decoding test of the wire types against the generated `Components.Schemas`, run on macOS) and by fixtures copied from the EP-43 OpenAPI examples. Unknown conflict `type` strings decode to `.unknown(String)`; unknown JSON keys are ignored; the Swift `UUID` encoder writes upper-case, the server answers lower-case; all comparisons are on `UUID` values, never on strings.

### D4. Push is a three-way diff against the base

`ListSyncPlanner.makePush(local:base:serverRevision:limits:now:) -> PushPlan` (pure):

1. Wire view of each local item: only items with a non-empty trimmed name; `quantity` clamped to 1...999; `note` = `trimmedNote` truncated to 200 (nil when empty); `sortOrder` as is; `status` as is. Texts are truncated to the limits (list name 80, item name 180, layout code 60, recipe name 150); `price` outside 0...100000 is sent as nil.
2. Items whose id is not in `base.items` are `upserts` with all fields and no `changed` (new). Items in both with a different wire value for any of the four fields are `upserts` with `changed` naming exactly those fields (`"quantity"`, `"note"`, `"sortOrder"`, `"status"`). Ids in `base.items` that are not in the local list are `deletes`. A differing list name gives `name`.
3. Order is deterministic: new items by `sortOrder` then id, changed items by id, deletes by id. At most `maxOperations` (100) operations go into one request; the rest remains for the next round. The plan records `sent`: the exact wire values of every item it contains.
4. Immutable fields (`productID`, `name`, `price`, `layoutCode`, recipe fields, `addedFromUpsell`) of an existing item are never diffed. A local edit of them (the app has none today; `mergePackage` only merges notes and quantities) stays local and is not synced; this is documented behaviour.

Empty plan: no push; the engine only pulls.

### D5. The applier merges a response into the current local list

`ListSyncApplier.apply(response:sent:base:to:) -> ApplyResult` (pure; `inout ShoppingList` plus a new base, new revision and notices). It runs inside `ListSyncHost.mutateList` so it sees the list as it is now, including edits the user made while the request was in flight. Per item and per field, with `r` the remote value, `s` the value that was sent (or the old base value when nothing was sent), `l` the current local wire value:

- `r == s`: keep local (it may be a longer raw note or a quantity above 999; no silent truncation of the user's text). New base is `r`.
- else if `l == s` (not edited since the request): set local to `r` and set `updatedAt` to now.
- else (edited during the request): keep local; the new base is `r`, so the next diff pushes the local value as a normal change.

Items: a remote live item that the client did not know (not in `base`, not in `sent`, not local) is inserted via the `IndooroModels` initialiser (D9), with `addedAt` and `updatedAt` set to now and the local-only fields empty. A remote live item that the client knew but that is missing locally was deleted locally during the request: it is not inserted, it joins the new base, and the next diff sends the delete. A remote tombstone removes the local item and the base entry (delete wins). In a snapshot response (`snapshot == true`), base items that are absent from `items` are treated as tombstones. The list name follows the same three-way rule. `serverRevision` becomes `response.revision`. Applying the same response twice changes nothing (idempotent).

### D6. Conflict notices

A push response carries `conflicts`: `FIELD_OVERRIDDEN` (our value replaced another device's value), `ITEM_DELETED` (our edit was dropped, the item was deleted elsewhere), `EDITED_BY_OTHER_DELETED` (we deleted an item that was edited elsewhere), `NAME_OVERRIDDEN`. `ListSyncConflictNotices.make(conflicts:namesBeforeApply:)` turns them into at most one `ListSyncNotice` per conflict with German text from one enum `ListSyncText` (item names resolved from the local list before `apply`, because tombstones carry no name). Examples (provisional wording): „Menge bei „Milch“: dein Wert 5 hat 2 von einem anderen Gerät ersetzt.“, „„Milch“ wurde woanders gelöscht, deine Änderung wurde verworfen.“, „„Brot“ gelöscht, obwohl es woanders geändert wurde.“, „Listenname: dein Name hat einen anderen ersetzt.“ Notices are informational (no choice is offered; EP-43 decided the rule), stored in the link until dismissed (at most 20, oldest dropped), and shown as a banner by the app. No German string appears outside `ListSyncText`.

### D7. Engine loop and failure handling

`ListSyncEngine` (actor) offers `enable(localListID:)`, `join(link:)`, `sync(localListID:)`, `rotateToken(localListID:)`, `stopSyncing(localListID:deleteServerCopy:)`. `sync` runs at most 8 rounds: read local list from the host; `makePush`; if the plan is empty, `pull(since: serverRevision)` and finish after applying; otherwise `push`, apply, and loop while the new diff is non-empty (a lost response is healed because the next diff is computed against the unchanged base: EP-43 makes the repeated push idempotent, a re-sent new item is a no-op, and the follow-up diff sends fields that were edited meanwhile). If the 8 rounds are not enough the link is marked `needsAnotherRound` and the schedule runs again.

Transport errors (`ListSyncTransportError`, mapped from `APIError` in the Apple target) and the resulting link status:

| Error | Meaning | Status and behaviour |
|---|---|---|
| offline, timeout, 5xx | transient | `.offline`; retry with back-off (D8); local data untouched |
| 429 | rate limit | `.waiting(until)` with the fixed wait of D12 (60 s default; reading `Retry-After` is open question 5), at least the back-off |
| 401 | header missing | programming error: `.paused(.rejected)`, no retry |
| 404 | list gone, token rotated or revoked, or server switch `indooro.shopping-lists.enabled=false` | `.paused(.serverCopyMissing)`; local list kept; one retry per app activation; user can stop syncing or enable again (new remote id) |
| 400 on pull (`since` too high) | server restored from older state | one reset to `since = 0` (snapshot) |
| 400 on push | data the client should have prevented | `.paused(.rejected(message))` |
| 409 on create | id exists | retry once with a new remote id |
| 422 `LIST_TOO_LARGE` | more than 200 live items | `.paused(.listTooLarge)`; local edits kept; resumes when the diff fits (remove items) |
| 503 on create | server capacity | `.paused(.serverFull)`; retried by the user |
| decoding | unexpected body | `.paused(.rejected)`; no retry |

Local data is never modified by a failed round. A push is never started while another round of the same link runs (the actor serialises).

### D8. Schedule (pure, `ListSyncSchedule`)

Provisional constants, all in one struct: local-change debounce 2 s; minimum 6 s between two pushes of one link (EP-43 default is 120 pushes per 600 s per client key, so one link needs at least 5 s; the margin is for two devices behind one address); poll every 30 s while the app is active and the synced list is visible or a tour with it is active, otherwise only on activation and after local changes; back-off after n consecutive failures `min(300, 5 * 2^(n-1))` seconds plus injected jitter 0...1 s, and never earlier than `Retry-After`. `nextAttempt(now:lastPush:failures:retryAfter:trigger:)` returns the earliest date. No timers run in the background (non-goal). Tests use fixed dates.

### D9. Enrolment and migration of the local list

"Migration" here means attaching an existing local list; no data is converted. `enable(localListID:)`:

1. Refuse before any network call: more than 200 items (`.tooManyItems(count)`), or blank list name. Items with an empty name are skipped and counted in the result.
2. Generate `remoteListID = UUID()`, call create with the (truncated) name. 201 gives the token. Store the token in the `ListTokenStore` first; if that fails, call delete with the token (best effort) and report `.tokenNotStored`; nothing stays on the server and no link is written.
3. Write the link with `serverRevision` 0 and an empty base, then run `sync`: all items are new upserts (at most 100 per request, so a list of 200 needs two pushes).
4. The local list is not changed; its ids stay. The `.indoorolist` export and import are untouched.

Joining (`join(link:)`): validate the link (D10), create a new local list with a placeholder name through the host, store the token, create the link with revision 0, run `sync`; the snapshot response fills items and name. A 404 on the first pull removes the new local list and the token again and reports `.invalidLink`. Joining a list that is already linked updates only the token and runs `sync`.

`ShoppingListItem` can only be constructed with a given id inside `IndooroModels`. This change adds one file `IndooroModels/ShoppingListItem+Remote.swift` with a public initialiser `init(remoteID:productID:name:price:layoutCode:quantity:note:sortOrder:status:sourceRecipeId:sourceRecipeName:addedFromUpsell:at:)`. It is additive and has no effect on other code. Alternative (decode through JSON) was rejected as fragile.

### D10. Share link and QR payload

`ListShareLink` (pure): `indooro-list://join?l=<remote list uuid, lower-case>#t=<token>`. The token sits in the URL fragment: fragments are not sent in HTTP requests, so a link that is pasted into a browser or logged by a server does not leak it by that route. The token must match `[A-Za-z0-9_-]{43}`; `l` must be a UUID; any other query item, a missing part, another scheme or host is rejected (`ListShareLink.parse` returns nil). The QR code encodes exactly this string (CoreImage `CIQRCodeGenerator`, Apple only); the scanner is the system camera, which opens the URL scheme, so no `AVCaptureSession` code and no camera permission is needed (a built-in scanner is an open question). The list name is not in the link (it comes from the server; avoids leaking content into chat previews).

Alternatives: a Universal Link (https URL on an Indooro domain) is more robust (no scheme hijacking, works in browsers) but needs a domain, a hosted `apple-app-site-association` file and an entitlement: team task, open question 3. A custom scheme can be claimed by another app; the impact is that this other app could read the token: documented, the same trust as sending the link by a chat app.

The share sheet shows, before the link or QR is revealed: „Jeder mit diesem Link kann die Liste lesen und ändern. Du kannst den Zugang jederzeit erneuern; dann verlieren alle anderen den Zugriff.“ Rotation (`rotateToken`) calls the endpoint, stores the new token and regenerates the link; old holders get 404 and see `.serverCopyMissing`.

### D11. Token storage

Protocol `ListTokenStore` (`token(for remoteListID:)`, `setToken(_:for:)`, `removeToken(for:)`), in-memory fake for tests. App implementation `KeychainListTokenStore`: `kSecClassGenericPassword`, service `at.ac.htl.leonding.indooro.list-token` (same prefix as the logger subsystem in `APIClient`), account = remote list id, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` (readable by a background refresh after first unlock, not copied to other devices or backups). Consequence: a restored phone has the list locally but no token; sync shows „Zugang fehlt“ and the user re-joins by link. Never in `lists.json`, `list-sync.json`, `UserDefaults`, logs (`Logger` interpolations use `privacy: .private` or omit; a task greps for it) or crash text. The header is set per request by the endpoint (`headers`), not by `AuthorizationProvider`, because EP-43 deliberately avoids `Authorization` (Quarkus OIDC would try to validate it).

### D12. Networking additions

`HTTPMethod.delete`; `Endpoint.headers: [String: String]` (default `[:]`, forwarded by `RawResponseEndpoint`, applied in `urlRequest`). `APIClient` already retries only `GET`; pulls use `RetryPolicy.none` too, because the engine owns retry and back-off (a hidden second retry layer would break the 429 handling). Endpoint types in `IndooroListSyncClient`: `CreateShoppingListEndpoint`, `PullShoppingListEndpoint(since:)`, `PushShoppingListChangesEndpoint`, `RotateShoppingListTokenEndpoint`, `DeleteShoppingListEndpoint` (response `EmptyResponse`, status 204). Paths relative to `APIEnvironment.baseURL` like the existing ones (`/mobile/shopping-lists`). `APIError.http` carries only status and message, not response headers, so the `Retry-After` header of a 429 cannot be read without changing every `switch` over `APIError`. Decision: the client uses a fixed default wait of 60 s for 429 and does not read `Retry-After` in this change (open question 5). `ListSyncSchedule` already accepts a `retryAfter` value, so adding it later changes only the adapter.

### D13. Data inventory (client side)

Sent to the server per list: name, per item `id`, `productId`, `name`, `price`, `layoutCode`, `quantity`, `note`, `sortOrder`, `status`, recipe id and name, `addedFromUpsell`. Never sent: device id, user name, location, store id, positions, selection state, archive flag, recipe ingredient details, timestamps. The request carries no cookie, no `Authorization` header, and `URLSession` keeps its existing configuration (`APIEnvironment.makeSessionConfiguration()`). Free text (list name, notes) can contain personal data; the opt-in dialog says so. The legal notice is a team task (TD-13).

## Risks / Trade-offs

- Same-field concurrent edits are decided by the server (later push wins); the earlier writer sees the result on the next pull without a notice (the server only informs the later pusher). Accepted by EP-43; mitigated by short poll interval while a tour is active.
- A reorder on one device rewrites `sortOrder` of every open item and produces one `changed: ["sortOrder"]` entry per item; two concurrent reorders interleave. Accepted (EP-43 open question 3); the client does not renumber after a pull.
- Two devices adding the same product give two items (union rule). The local duplicate rule (`addProduct`) only applies to local adds. A "merge duplicates" hint is a follow-up idea.
- A lost create response leaves an orphan server list for up to 90 days (D2). It holds list content; the list name and items are what the user typed. Documented in the opt-in text.
- Custom URL scheme can be claimed by another app (D10).
- The wire types are copied from a design that is not yet implemented; EP-43 can change before merge. Mitigation: hard dependency, group 0 re-verification, fixtures from the merged OpenAPI.
- Polling costs battery and traffic; deltas are small and polling runs only while the app is active.
- Test double drift: the fake server in the tests re-implements the EP-43 rule; it can drift from the real Java planner. Mitigation: a cross-language vector file is a follow-up idea (open question 6); until then the macOS/`api-tests` smoke task (group 7, `(Mensch: Team)`) runs the real client against a local backend once.

## Migration

Additive. `lists.json` schema v2 and `ShoppingListSnapshot` do not change; `list-sync.json` is new and optional (absent means no list is synced). Removing the feature: delete the file and the Keychain items; lists are unaffected. Existing users see nothing until they enable sync for a list. The `.indoorolist` export and import keep working and stay the offline way to share.

## Test Strategy

Linux (`swift test` in `Packages/IndooroKit`): planner tables (new item, each changed field, delete, rename, name-only, 100-operation chunking, clamp and truncation, skipped empty names), applier tables (every branch of D5 including in-flight edit, local delete in flight, tombstone, snapshot with missing items, idempotence), notices, schedule, share link round trip and rejection table, limits. Model-based tests with `FakeListServer` (EP-43 rules) and two or three engines on `InMemoryListSyncHost`: scripted scenarios of the EP-43 spec (different fields, same field, edit versus delete, two additions, offline then online, rotated token, tombstone floor snapshot, 422, 429, lost response) and a seeded random test (fixed seeds, 200 runs, random edits and random sync order, then full sync): all devices equal the server, no deleted item reappears, no addition is lost, a second sync changes nothing. macOS: endpoint request tests (`EndpointRequestTests` style: header, method, path, body), file store tests, Keychain test, and the generated-type decoding test. Verification of the app wiring is `(Lokal: macOS/Xcode)`.

## Open Questions (for the team)

1. TD-13 (EP-43): server copy acceptable at all, token or accounts? This change cannot start before that and not before EP-43 is merged. With accounts instead of tokens, D2, D10 and D11 change.
2. Notice wording and tone (D6) and the opt-in privacy text: German review by a team member `(Mensch: Team)`; legal wording is part of TD-13.
3. Custom URL scheme (D10) or Universal Link on an Indooro domain (needs a domain and an entitlement)?
4. Should the app include its own QR scanner (camera permission text, `AVCaptureSession`) or rely on the system camera?
5. Read `Retry-After` for 429 (needs `APIError` to carry headers) or keep the fixed 60 s default (D12)?
6. Share conformance vectors between the Java merge planner and the Swift fake server (a JSON file in a shared place, owned by the contract lane)?
7. Poll interval of 30 s and debounce of 2 s are provisional (D8).
8. After a restore on a new phone the token is missing (D11): acceptable, or should the token live in iCloud Keychain (synchronisable, leaves the device)?
