## ADDED Requirements

### Requirement: A server copy of a list is created anonymously and guarded by a token
`POST /api/mobile/shopping-lists` SHALL create a server copy from a client-chosen list UUID `id` and a `name` of 1 to 80 characters after trimming. The server SHALL generate a random token of 32 bytes (base64url), SHALL store only its SHA-256 hash, SHALL return the token once in the response together with `id`, `name` and `revision` 0, and SHALL answer HTTP 201. It SHALL answer 409 when the id exists, 400 for an invalid name, and 503 when the number of lists reached `indooro.shopping-lists.max-lists`. Creating a list SHALL NOT require login, a customer account, a device identifier, a store or a position. All further operations SHALL require the header `X-Indooro-List-Token`: a missing header SHALL give 401, an unknown list id and a wrong token SHALL give the same 404.

#### Scenario: List is created
- **GIVEN** a client with a new list UUID
- **WHEN** it posts the list name
- **THEN** the response is 201 with a token of 43 characters and the database holds the token hash but not the token

#### Scenario: Id already exists
- **GIVEN** a server copy with id X exists
- **WHEN** a client creates a list with id X
- **THEN** the response is 409 and the existing list and its token are unchanged

#### Scenario: Wrong token and unknown list are indistinguishable
- **GIVEN** a server copy with id X
- **WHEN** a client reads X with a wrong token and reads an unknown id Y with any token
- **THEN** both responses are 404 with the same message

#### Scenario: Token missing
- **WHEN** a client reads an existing list without the header `X-Indooro-List-Token`
- **THEN** the response is 401

### Requirement: Changes are pushed as patches against a server revision
`POST /api/mobile/shopping-lists/{listId}/changes` SHALL accept `baseRevision` (the last revision the client applied), an optional `name`, `upserts` and `deletes` with at most 100 operations in total. New items SHALL carry all fields: client UUID `id`, optional `productId`, `name` (1 to 180 characters), optional `price` (0 to 100000), optional `layoutCode` (at most 60), `quantity` (1 to 999), optional `note` (at most 200), optional `sortOrder`, `status` (`open`, `done`, `missing`, `skipped`), optional `sourceRecipeId`, `sourceRecipeName`, and `addedFromUpsell`. For an existing item only the fields named in `changed`, restricted to `quantity`, `note`, `sortOrder` and `status`, SHALL be applied; other names SHALL give 400; all other fields of an existing item are immutable and SHALL be ignored. The whole push SHALL run in one transaction after locking the list. The list `revision` SHALL be incremented by one when at least one value changed and SHALL stay unchanged otherwise. A push SHALL be rejected as a whole with 422 when the list would exceed 200 live items or 400 rows including tombstones.

#### Scenario: New item is added
- **GIVEN** a list at revision 3
- **WHEN** a client pushes with `baseRevision` 3 one new item
- **THEN** the response has `revision` 4 and contains the item with `revision` 4

#### Scenario: Different fields of one item are edited concurrently
- **GIVEN** an item with quantity 1 and status `open`, and two clients with `baseRevision` 3
- **WHEN** client A pushes `changed: ["quantity"]` with quantity 2 and then client B pushes `changed: ["status"]` with status `done`
- **THEN** the item ends with quantity 2 and status `done`, and neither push reports a conflict

#### Scenario: Retried push is idempotent
- **GIVEN** a push was applied and its response was lost
- **WHEN** the client sends the same push again
- **THEN** the list revision does not change and the response has no conflicts

#### Scenario: Unknown field in changed
- **WHEN** a push names `name` or `price` in `changed` of an existing item
- **THEN** the response is 400 and nothing is stored

#### Scenario: List would become too large
- **GIVEN** a list with 199 live items
- **WHEN** a push adds two new items
- **THEN** the response is 422 and no item of that push is stored

### Requirement: Conflicts follow a fixed rule and are reported
The server SHALL resolve conflicts by arrival order within the locked transaction and SHALL NOT use client clocks. For a field named in `changed`, when the pushed value differs from the stored value and the stored field revision is greater than `baseRevision`, the pushed value SHALL be applied and the response SHALL list a conflict `FIELD_OVERRIDDEN` with item id, field, `serverValue` (the value before) and `appliedValue`. An upsert for a deleted item SHALL be dropped with a conflict `ITEM_DELETED`. A delete SHALL win over concurrent edits: the item becomes a tombstone without name and note, and when a field was edited after `baseRevision` the response SHALL list `EDITED_BY_OTHER_DELETED`. A different `name` of the list SHALL be applied and, when the name was changed after `baseRevision`, reported as `NAME_OVERRIDDEN`. New items from different clients SHALL both be kept. The server SHALL NOT renumber `sortOrder` and SHALL NOT add quantities arithmetically.

#### Scenario: Same field edited concurrently
- **GIVEN** an item with quantity 1 and two clients with `baseRevision` 3
- **WHEN** client A pushes quantity 2 and then client B pushes quantity 5 for the same item
- **THEN** the item ends with quantity 5 and B's response contains `FIELD_OVERRIDDEN` with `serverValue` 2 and `appliedValue` 5, while A's push had no conflict

#### Scenario: Edit meets delete
- **GIVEN** client A deleted an item at revision 4 and client B has `baseRevision` 3
- **WHEN** B pushes `changed: ["note"]` for that item
- **THEN** the item stays deleted and B's response contains `ITEM_DELETED`

#### Scenario: Delete meets edit
- **GIVEN** client A changed the status of an item at revision 4 and client B has `baseRevision` 3
- **WHEN** B deletes the item
- **THEN** the item is a tombstone and B's response contains `EDITED_BY_OTHER_DELETED`

#### Scenario: Two additions
- **GIVEN** two clients add different new items with the same `baseRevision`
- **WHEN** both pushes are applied in either order
- **THEN** the list contains both items

### Requirement: Clients read a snapshot or a delta by revision
`GET /api/mobile/shopping-lists/{listId}?since=N` SHALL return `revision`, `name`, `snapshot` and `items`. For `since` 0 or lower than the list's tombstone floor the response SHALL be a full snapshot (`snapshot` true, live items only). Otherwise it SHALL be a delta (`snapshot` false) with every item whose revision is greater than `since`, deleted items as tombstones with only `id`, `deleted` true and `revision`. `since` greater than the list revision SHALL give 400. A read SHALL set `last_access_at` when it is older than 24 hours. A push response SHALL have the same shape as a delta for `baseRevision` plus the field `conflicts`.

#### Scenario: Delta contains a tombstone
- **GIVEN** a client at revision 3 and an item deleted at revision 4
- **WHEN** it reads with `since=3`
- **THEN** the response is a delta with revision 4 containing the item as tombstone

#### Scenario: Client was offline longer than the tombstones live
- **GIVEN** tombstones up to revision 6 were purged and the floor is 6
- **WHEN** a client reads with `since=4`
- **THEN** the response is a full snapshot with live items only

#### Scenario: since in the future
- **GIVEN** a list at revision 7
- **WHEN** a client reads with `since=9`
- **THEN** the response is 400

### Requirement: The token can be rotated and the list deleted
`POST /api/mobile/shopping-lists/{listId}/token` SHALL replace the stored hash, return a new token once and make the old token invalid at once. `DELETE /api/mobile/shopping-lists/{listId}` SHALL delete the list with all items and answer 204; afterwards the list id SHALL answer 404.

#### Scenario: Token rotation revokes access
- **GIVEN** two holders of token T
- **WHEN** one holder rotates the token and receives T2
- **THEN** reading with T gives 404 and reading with T2 gives 200

#### Scenario: Owner deletes the list
- **WHEN** a holder deletes the list
- **THEN** the response is 204 and the list and its items no longer exist in the database

### Requirement: The server copy stores no customer identity and limits retention
The server SHALL store for a list only the id, name, items, token hash, revisions and timestamps; it SHALL NOT store IP address, user agent, device identifier, account, store or position, SHALL NOT log request bodies or the token, and SHALL NOT use list content for upsell, search, analytics or export. The daily retention job SHALL delete lists whose `updated_at` and `last_access_at` are both older than `indooro.retention.shopping-list-idle-days` (default 90) and SHALL delete tombstones older than `indooro.retention.shopping-list-tombstone-days` (default 30), raising the list's tombstone floor to the highest purged revision. WHEN `indooro.shopping-lists.enabled` is `false`, every list route SHALL answer 404.

#### Scenario: Idle list is purged
- **GIVEN** a list last written and last read 91 days ago
- **WHEN** the retention job runs
- **THEN** the list and its items are deleted

#### Scenario: Read keeps a list alive
- **GIVEN** a list last written 91 days ago and read 2 days ago
- **WHEN** the retention job runs
- **THEN** the list still exists

#### Scenario: Tombstone purge raises the floor
- **GIVEN** a tombstone with revision 6 older than 30 days
- **WHEN** the retention job runs
- **THEN** the tombstone row is gone and the list's tombstone floor is at least 6

#### Scenario: No identity in stored data
- **WHEN** the schema of `shopping_lists` and `shopping_list_items` is inspected
- **THEN** it has no column for IP address, user agent, device id, account or position

#### Scenario: Feature switched off
- **GIVEN** `indooro.shopping-lists.enabled=false`
- **WHEN** any list route is called
- **THEN** the response is 404

### Requirement: Write routes are rate limited per client
`MobileRateLimitFilter` SHALL limit `POST /api/mobile/shopping-lists` in the group `shopping-list-create` (default 10 requests per 3600 seconds) and `POST /api/mobile/shopping-lists/{id}/changes` and `POST /api/mobile/shopping-lists/{id}/token` in the group `shopping-list-sync` (default 120 requests per 600 seconds), per client key, answering 429 with `Retry-After`, with the limits configurable under `indooro.ratelimit.shopping-list-create.*` and `indooro.ratelimit.shopping-list-sync.*`. The versioned paths under `/api/v1/mobile/` SHALL share the limit.

#### Scenario: Too many creates
- **GIVEN** the create limit is 2 per window
- **WHEN** a client creates a third list
- **THEN** the response is 429 with a `Retry-After` header

#### Scenario: Reads are not limited by this filter
- **WHEN** a client reads a list 200 times
- **THEN** none of the responses is 429 from the filter
