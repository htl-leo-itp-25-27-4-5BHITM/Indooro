## Why

`ProductsByIdsEndpoint.init` (the queue row calls it `ProductsByIdsRequest`; the type is the endpoint of `GET /products/by-ids`) ends the process when it gets more than 100 distinct ids. Verified 2026-12-07 on `origin/eng/integration` (`f7a54293`):

- `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift`, lines 103-117: `precondition(distinct.count <= Self.maxIDs, "by-ids accepts at most 100 ids; callers batch")`. A caller bug (a list with 101 distinct product ids that skips batching) crashes the app instead of failing one refresh.
- The case cannot be unit-tested: `Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift` tests exactly 100 ids (`testHundredIdsAreAccepted`) and nothing above, because XCTest cannot catch a trap. The spec scenario of EP-79 "More than 100 products" is only covered one level up, in the pure `ShoppingListRefresh.batches`.
- The backend refuses the same input: `ProductResource.parseIds` (`backend/indooro_server/.../resource/ProductResource.java`, `MAX_BY_IDS = 100`) answers 400 "At most 100 ids per request". So the client limit is a mirror of a server rule, and breaking it is a recoverable error everywhere except in the client.
- Callers: none in the package sources or in the app target today. `ShoppingListRefreshCoordinator` (IndooroModels, Linux) batches with `ShoppingListRefresh.batches(ids)` (size 100) and talks to a `host.fetchProducts(ids:storeKey:)` protocol; the app adapter that builds a `ProductsByIdsEndpoint` is EP-79 task 4.5b (open, `(Lokal: macOS/Xcode)`). The signature can therefore change now without a migration.

Source: "Found, not fixed" of PR #468 (EP-79), queue row EP-117.

## What Changes

- `ProductsByIdsEndpoint.init(ids:storeID:storeCode:)` becomes `throws`. More than `maxIDs` (100) distinct ids throws `ProductsByIdsEndpoint.IDLimitError.tooManyIDs(count:max:)` (`count` is the number of distinct ids). The `precondition` is removed. Up to 100 distinct ids behave exactly as before (deduplicated, ascending, same query).
- `IDLimitError` is a nested `Error, Equatable, Sendable` enum in `ProductEndpoints.swift`; `APIError` is not changed (the error is raised before any request exists, so it is not a transport error).
- Tests first: `ProductsByIdsEndpointTests` gets the cases that were untestable (101 distinct ids throw, 101 inputs with duplicates that reduce to 100 do not, the error carries count and max, 100 still works). The existing tests get a `try` where they build the endpoint.
- A consistency test pins `ProductsByIdsEndpoint.maxIDs` to the batch size of the Linux-tested refresh logic.
- Decision: throwing init, not batching inside the type (design D1).

## Capabilities

- Modified: `ios-backend-integration`, one ADDED requirement "By-ids request refuses more than 100 ids without crashing". The existing requirement "iOS app consumes a fixed set of anonymous routes" (which EP-79 MODIFIES in `add-shopper-list-refresh-by-ids`, not archived) is not touched, so the two deltas do not collide.

## Impact

- Files (lane `swift`, single writer): `Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift` (init and one nested type, about 15 lines), `Packages/IndooroKit/Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift` (additions and `try`). About 60 to 100 changed lines, one short session.
- Dependencies: hard EP-79 (merged-open-human-tasks, counts as merged). Soft: none. Conflicts: EP-79 task 4.5b (app adapter) will call the throwing init; if it lands first it must add `try`, which is a one-token change.
- Verification platform: `IndooroNetworking` is Apple-only. `Package.swift` builds only `IndooroModels`, `IndooroNavigation`, `IndooroUpsell`, `IndooroOfflinePackage`, replay and test-support targets on Linux (`coreOnly`), and `.github/workflows/swift-linux.yaml` runs that set. `IndooroNetworkingTests` run only in the macOS job `swift-tests` of `.github/workflows/ios.yaml` (`swift test` in `Packages/IndooroKit`), which runs on non-draft PRs. Cloud class 2.
- Not in the change: batching or an HTTP call inside the type, changes to `ShoppingListRefresh` or the coordinator, the app adapter (EP-79 4.5b), rejecting empty or non-positive ids (design open question 2), backend, OpenAPI.
