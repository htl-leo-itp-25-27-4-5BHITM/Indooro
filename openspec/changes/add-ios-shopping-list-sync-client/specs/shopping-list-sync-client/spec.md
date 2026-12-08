## ADDED Requirements

### Requirement: Sync is opt-in per list and off by default
The iOS app SHALL NOT send any list content to the server unless the customer switches synchronisation on for that list. Before the first request the app SHALL show a German explanation that the list name and items (including notes) are stored on the server, that everyone who holds the access link can read and change the list, and that the server copy is deleted after 90 days without use. Lists without a link SHALL NOT cause any network request of this feature. The state of the switch SHALL be stored per list in `list-sync.json`, not in `lists.json`.

#### Scenario: Fresh install
- **GIVEN** the app was just installed and a default list exists
- **WHEN** the app runs and the lists screen is used
- **THEN** no request to `/mobile/shopping-lists` is made

#### Scenario: Customer declines the explanation
- **GIVEN** the explanation is shown after switching sync on
- **WHEN** the customer cancels
- **THEN** no request is made and no link, token or file entry exists

#### Scenario: Lists file is unchanged
- **GIVEN** sync is on for one list
- **WHEN** `lists.json` is read by an older app version
- **THEN** it decodes as schema v2 without sync fields

### Requirement: Enabling sync attaches the existing local list with unchanged ids
Enabling sync SHALL refuse a list with more than 200 items before any request, SHALL create the server copy with a newly generated remote list id and the trimmed list name truncated to 80 characters, SHALL store the returned token in the token store before any further request, and SHALL then push all items as new items with their existing item UUIDs, at most 100 operations per request. If the token cannot be stored, the app SHALL delete the just created server copy (best effort), SHALL report the failure and SHALL NOT keep a link. A 409 on create SHALL be retried once with a new remote list id. The local list, its id and its item ids SHALL stay unchanged.

#### Scenario: Existing list with 150 items is enabled
- **GIVEN** a local list with 150 items and a server that accepts all requests
- **WHEN** the customer enables sync
- **THEN** one create and two pushes (100 and 50 items) are sent, the link has the server revision of the last response and the local item ids are unchanged

#### Scenario: List is too large
- **GIVEN** a local list with 201 items
- **WHEN** the customer enables sync
- **THEN** the app shows a German message naming the limit of 200 and sends no request

#### Scenario: Token cannot be stored
- **GIVEN** the token store fails on write
- **WHEN** the create response arrives
- **THEN** the app sends a delete for the new server copy, shows an error and has no link for the list

#### Scenario: Lost create response
- **GIVEN** the first create attempt failed after the server stored the list
- **WHEN** the customer tries again
- **THEN** the app uses a new remote list id and the second create succeeds

### Requirement: Local changes are pushed as patches against the last synced state
The sync engine SHALL compute each push from the current local list and the stored base (the server-known values of `quantity`, `note`, `sortOrder` and `status` per item and the list name): items missing from the base SHALL be sent as new items with all fields and without `changed`; items with a different value in one of the four mutable fields SHALL be sent with `changed` naming exactly those fields; base items missing locally SHALL be sent as deletes; a different list name SHALL be sent as `name`. Quantity SHALL be clamped to 1 to 999, the note SHALL be the trimmed note truncated to 200 characters or absent, and texts SHALL be truncated to the server limits. Items with an empty name SHALL NOT be sent. Changes to `name`, `price`, `layoutCode` and recipe fields of an existing item SHALL NOT be synced. A request SHALL contain at most 100 operations. With no difference the engine SHALL NOT push.

#### Scenario: Only the changed field is named
- **GIVEN** a synced item with quantity 1 and status open
- **WHEN** the customer sets quantity 3 and syncs
- **THEN** the push contains the item with `changed` equal to `["quantity"]`

#### Scenario: New item and deleted item
- **GIVEN** a synced list with items A and B
- **WHEN** the customer adds C, removes B and syncs
- **THEN** the push has an upsert for C without `changed` and a delete for B and none for A

#### Scenario: No difference
- **GIVEN** the local list equals the base
- **WHEN** a sync runs
- **THEN** no push is sent and one pull with `since` equal to the stored revision is sent

#### Scenario: Values beyond server limits
- **GIVEN** an item with quantity 1200 and a 300 character note
- **WHEN** the plan is made
- **THEN** the push has quantity 999 and a note of 200 characters, the local item is not modified, and the next plan after the response is empty

#### Scenario: Immutable field edited locally
- **GIVEN** a synced item whose local price was changed
- **WHEN** the plan is made
- **THEN** the item does not appear in the push

### Requirement: Server changes are applied without losing edits made during the request
The sync engine SHALL apply a server response to the list as it is at that moment, per item and per mutable field: when the remote value equals the value that was sent, the local value SHALL be kept; otherwise, when the local value is still the value that was sent, the local value SHALL be replaced by the remote value and `updatedAt` set to the current time; otherwise (edited during the request) the local value SHALL be kept and sent in the next round. A remote live item that the device did not know SHALL be inserted with the remote id and fields, and `addedAt` and `updatedAt` set to the current time. A remote live item that the device knew but that is missing locally SHALL NOT be re-inserted and SHALL be deleted on the server in the next round. A remote tombstone SHALL remove the local item. In a snapshot response, base items missing from the snapshot SHALL be removed locally. The new base and the stored revision SHALL be the server's. Applying the same response twice SHALL change nothing. Applying a response SHALL NOT start another push cycle by itself.

#### Scenario: Remote edit of another field
- **GIVEN** a device with quantity 1 and status open, and the server has status done from another device
- **WHEN** a pull is applied
- **THEN** the local status is done and the local quantity is unchanged

#### Scenario: Local edit during the request
- **GIVEN** a push with quantity 2 is in flight and the customer then sets quantity 4
- **WHEN** the response with quantity 2 is applied
- **THEN** the local quantity stays 4, the base has 2 and the next push sends quantity 4

#### Scenario: Item deleted locally during the request
- **GIVEN** a pull is in flight that returns item A as live and the customer deleted A meanwhile
- **WHEN** the response is applied
- **THEN** A is not inserted and the next push contains a delete for A

#### Scenario: Remote deletion
- **GIVEN** the server returns a tombstone for item B
- **WHEN** it is applied
- **THEN** B is removed from the local list and from the base

#### Scenario: Snapshot after a long offline time
- **GIVEN** the base has items A, B and C and the server answers with a snapshot containing A and D
- **WHEN** it is applied
- **THEN** B and C are removed locally, D is inserted and the revision is the snapshot's

#### Scenario: Idempotent apply
- **GIVEN** a response was applied
- **WHEN** the same response is applied again
- **THEN** the list and the base are equal to the state after the first apply

### Requirement: Overridden changes are reported in German and never block sync
For every conflict of a push response (`FIELD_OVERRIDDEN`, `ITEM_DELETED`, `EDITED_BY_OTHER_DELETED`, `NAME_OVERRIDDEN`) the app SHALL create one notice with German text from a single text source, naming the item (resolved from the local list before the response was applied) or the list name and the field. An unknown conflict type SHALL create a generic notice. Notices SHALL be kept until dismissed, at most 20 per list, and SHALL NOT stop or delay synchronisation.

#### Scenario: Own edit overrode another value
- **GIVEN** a push response contains `FIELD_OVERRIDDEN` for item „Milch“, field `quantity`, server value 2, applied value 5
- **WHEN** the notices are made
- **THEN** one notice names „Milch“, the field and both values in German

#### Scenario: Own edit lost against a deletion
- **GIVEN** a push response contains `ITEM_DELETED` for an item that was „Brot“ locally
- **WHEN** the notices are made
- **THEN** the notice names „Brot“ and states that the change was discarded, and the item is removed locally by the tombstone

#### Scenario: Unknown type
- **GIVEN** a response conflict with an unknown type string
- **WHEN** the notices are made
- **THEN** a generic notice is created and decoding does not fail

### Requirement: Failures keep local data and are retried with back-off
A failed request SHALL NOT modify the local list. Transient errors (offline, timeout, 5xx) SHALL set the status to offline and SHALL be retried after `min(300, 5 * 2^(n-1))` seconds plus at most 1 second jitter for n consecutive failures; 429 SHALL wait at least 60 seconds; 404 on an existing link SHALL pause the link as "server copy missing", keep the local list and be retried once per app activation; 422 `LIST_TOO_LARGE` SHALL pause the link as "list too large" and keep the local edits; 400 on a push, 401 and undecodable bodies SHALL pause the link as rejected without retry; 400 on a pull SHALL be answered by one pull with `since` 0. The app SHALL show the status of each synced list in German. A lost response SHALL be healed by the next round without duplicating items.

#### Scenario: Offline
- **GIVEN** the device is offline and the customer changes a quantity
- **WHEN** a sync is attempted
- **THEN** the status is offline, the local change is kept, and after the connection returns one push contains the change

#### Scenario: Lost push response
- **GIVEN** a push added item C and its response was lost
- **WHEN** the next sync runs
- **THEN** C is sent again, the server list has C once, and the base contains C

#### Scenario: Server copy deleted by the retention job
- **GIVEN** the server answers 404 for a linked list
- **WHEN** a sync runs
- **THEN** the link is paused as "server copy missing", the local list and its items are unchanged, and no notice about lost data is shown

#### Scenario: Back-off
- **GIVEN** three consecutive failures
- **WHEN** the schedule is asked for the next attempt
- **THEN** the delay is 20 seconds plus jitter of at most 1 second

### Requirement: Sync runs only while the app is active and respects the server rate limit
The app SHALL start a sync when the app becomes active, 2 seconds after the last local change of a synced list, and every 30 seconds while the app is active and a synced list is visible or its tour is active. It SHALL NOT push more often than once per 6 seconds per list and SHALL NOT sync in the background. These values SHALL be defined in one structure and be provisional.

#### Scenario: Burst of edits
- **GIVEN** the customer ticks five items within 3 seconds
- **WHEN** the schedule computes the next push
- **THEN** one push is planned, not earlier than 2 seconds after the last change and 6 seconds after the previous push

#### Scenario: App in the background
- **GIVEN** the app is not active
- **WHEN** time passes
- **THEN** no sync is started

### Requirement: The access token is shared as a link or QR code and is a secret
The app SHALL represent a share as `indooro-list://join?l=<remote list uuid>#t=<token>` with the token of 43 base64url characters in the URL fragment, SHALL show it as link and QR code only after a German warning that everyone with it can read and change the list, and SHALL reject any link that has another scheme or host, an invalid UUID, a token that is not 43 characters of `A-Z a-z 0-9 - _`, a missing part or additional query items. Joining SHALL create a new local list linked to the remote id, store the token, and fill the list from the snapshot; a 404 on the first pull SHALL remove the new list and the token and report an invalid link. Joining a list that is already linked SHALL only replace the token. The customer SHALL be able to renew the token (rotation), after which the new link is shown and the old token is no longer used.

#### Scenario: Link round trip
- **GIVEN** a remote list id and a token
- **WHEN** a link is built and parsed
- **THEN** the parse result has the same id and token and the token is not in the path or query

#### Scenario: Malformed link
- **GIVEN** links with token length 42, an extra query item, scheme `https` and a missing fragment
- **WHEN** each is parsed
- **THEN** each is rejected

#### Scenario: Join succeeds
- **GIVEN** a valid link and a server list with three items
- **WHEN** the customer opens the link
- **THEN** a new local list with the server name and three items exists and is linked

#### Scenario: Join with a revoked token
- **GIVEN** a valid-looking link whose token was rotated
- **WHEN** the customer opens the link
- **THEN** the first pull answers 404, no local list remains, no token remains and the customer sees that the link is invalid

#### Scenario: Token rotation
- **GIVEN** a linked list
- **WHEN** the customer renews access
- **THEN** the new token replaces the old one in the token store and the shown link carries the new token

### Requirement: The token is stored only in the device-local Keychain and never logged
The app SHALL store the token of each remote list only in the Keychain with accessibility `AfterFirstUnlockThisDeviceOnly` and the remote list id as account, SHALL send it only in the request header `X-Indooro-List-Token`, and SHALL NOT write it to `lists.json`, `list-sync.json`, `UserDefaults`, logs, notices, error messages, URL paths or query items. When the token is missing for a link, the status SHALL be "Zugang fehlt" and no request SHALL be sent.

#### Scenario: Request shape
- **GIVEN** a pull for a linked list
- **WHEN** the request is built
- **THEN** the token is in the header `X-Indooro-List-Token`, and neither the path nor the query contains it, and there is no `Authorization` header

#### Scenario: Files contain no token
- **GIVEN** a linked list was synced
- **WHEN** `lists.json` and `list-sync.json` are searched for the token string
- **THEN** it is not found

#### Scenario: Token missing after restore
- **GIVEN** a link exists but the Keychain has no item for it
- **WHEN** a sync is triggered
- **THEN** no request is sent and the status is "Zugang fehlt"

### Requirement: Only list content is sent and no identity is added
A request of this feature SHALL contain only the fields defined by the server contract for the list name and the items (`id`, `productId`, `name`, `price`, `layoutCode`, `quantity`, `note`, `sortOrder`, `status`, `sourceRecipeId`, `sourceRecipeName`, `addedFromUpsell`) plus the token header. The app SHALL NOT add a device identifier, customer name, location, store id, selection state, tour state, route mode, archive flag, recipe ingredient details or timestamps, and SHALL NOT send cookies or an `Authorization` header for these calls.

#### Scenario: Body of a new item
- **GIVEN** an item with recipe ingredient details and `mappingConfidence` set
- **WHEN** the push body is encoded
- **THEN** the JSON has no key `ingredientName`, `ingredientQuantity`, `ingredientUnit`, `mappingConfidence`, `manuallyConfirmed`, `addedAt` or `updatedAt`

### Requirement: Ending sync and deleting lists are explicit and never silent
The customer SHALL be able to stop syncing a list (keep the server copy until its idle purge, with a German hint) and to delete the server copy (a delete request; 404 counts as done; on failure the link stays and an error is shown). Stopping or deleting SHALL remove the link and the token and SHALL NOT change the local list. Deleting a locally synced list SHALL ask whether the server copy is deleted too; no server copy SHALL be deleted without that answer. A tombstone from the server SHALL NOT delete a local list. The `.indoorolist` export and import SHALL keep working unchanged.

#### Scenario: Stop syncing
- **GIVEN** a linked list
- **WHEN** the customer stops syncing without deleting the server copy
- **THEN** the link and token are removed, the list and items remain, and no request is sent

#### Scenario: Delete server copy while offline
- **GIVEN** a linked list and no connection
- **WHEN** the customer chooses to delete the server copy
- **THEN** an error is shown and the link and token stay

#### Scenario: Delete a synced local list
- **GIVEN** a synced list and another list exist
- **WHEN** the customer deletes the synced list
- **THEN** the app asks about the server copy first and deletes it only after the customer agrees

### Requirement: The sync core is portable and tested without Apple frameworks
The engine, planner, applier, notices, schedule, share link codec and limits SHALL live in the target `IndooroListSync`, which SHALL depend only on Foundation and `IndooroModels`, SHALL be part of the portable (`coreOnly`) target set, and SHALL be built and tested by `swift test` on Linux. Network, Keychain, file and view code SHALL live outside this target behind protocols (`ListSyncTransport`, `ListSyncHost`, `ListSyncStateStore`, `ListTokenStore`). The tests SHALL include a model-based test with an in-memory server that implements the documented server conflict rule, and a seeded random test with fixed seeds.

#### Scenario: Linux build
- **WHEN** `swift build --build-tests` and `swift test` run on Linux in `swift/indooro-EinkaeuferFinal/Packages/IndooroKit`
- **THEN** `IndooroListSync` and `IndooroListSyncTests` are built and pass and the executed test count is at least that of the base commit

#### Scenario: Convergence of random edits
- **GIVEN** three in-memory devices with random edits (quantity, status, note, sortOrder, add, delete) and random sync order for fixed seeds
- **WHEN** every device syncs twice at the end
- **THEN** all devices and the in-memory server hold the same items and values, no deleted item reappears, no added item is lost, and a further sync changes nothing
