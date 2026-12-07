## Context

`ProductsByIdsEndpoint` is a pure URL builder (`Endpoint` protocol, one request per value). The server accepts at most 100 distinct positive ids (`ProductResource.MAX_BY_IDS`, 400 above). Batching already exists one layer up: `ShoppingListRefresh.batches(_:size:)` (IndooroModels, Linux-tested, size 100) is driven by `ShoppingListRefreshCoordinator`, which calls `host.fetchProducts(ids:storeKey:)` per batch. The only code that builds the endpoint is the not yet written app adapter (EP-79 task 4.5b) and the tests.

## Goals / Non-goals

- Goals: no trap on a caller bug; the over-limit case is unit-testable; no behaviour change up to 100 ids.
- Non-goals: moving batching, validating other id properties, changing the coordinator, backend or contract.

## Decisions

**D1. Throwing init, not batching inside the type.** `Endpoint` models exactly one HTTP request (path, query, one `Response`). A type that holds 250 ids would have to be several requests with merged answers (`Response = RawJSON` is one body), which changes the protocol shape and duplicates `ShoppingListRefresh.batches` and the coordinator's partial-failure and generation rules (a later batch failing keeps earlier results). The limit is a property of one request, so the request type reports it. Alternatives rejected: (a) failable init returning `nil` (loses count and limit, callers cannot log a cause); (b) clamping to the first 100 ids (silently drops products, wrong answer without signal); (c) keeping `precondition` and testing it with a subprocess (no XCTest support, still crashes in production).
Cost: callers write `try`. There is no production caller yet, so the cost is zero now.

**D2. Typed error local to the type.** `public enum IDLimitError: Error, Equatable, Sendable { case tooManyIDs(count: Int, max: Int) }` nested in `ProductsByIdsEndpoint`. `APIError` models failed exchanges (offline, transport, http, decoding, cancelled); extending it for a pre-request caller error would force every `switch` over `APIError` to change. `count` is the distinct count (what the limit is measured on), `max` is `maxIDs`.

**D3. Limit is measured after deduplication**, as today: 150 inputs that contain 100 distinct ids are valid.

**D4. Linux.** Nothing portable changes, so nothing can move to Linux. The constant duplicated between `ProductsByIdsEndpoint.maxIDs` (Apple-only target) and `ShoppingListRefresh.batchSize` (portable target) is pinned by one macOS test (verified 2026-12-07: `IndooroNetworkingTests` depends only on `IndooroNetworking` and `IndooroTestSupport`, so the task adds `"IndooroModels"` to that target's dependencies in `Package.swift`, one token; `IndooroModels` is portable and builds on Apple too).

## Error cases

101 or more distinct ids: throws, no request built. Empty ids: unchanged (builds `ids=`; the server answers 400). Callers that batch with `ShoppingListRefresh.batches` never hit the error.

## Risks

Low. A source-incompatible signature change; the only call sites are in `ProductsByIdsEndpointTests` (5 `ProductsByIdsEndpoint(` uses; three already sit inside `try query(...)`, so only `testHundredIdsAreAccepted` and `testRetryPolicyAndTimeout` need `throws` and `try`) and are updated in the same commit. Unverified until the macOS job runs: nothing here compiles on Linux.

## Open questions for the team

1. Product choice, not decided here: should the type offer a convenience `static func requests(ids:storeID:storeCode:) -> [ProductsByIdsEndpoint]` that splits for the caller? It would be a pure function that calls the throwing init per chunk and could be added later without breaking D1. The routine default is no (the coordinator already batches).
2. Should the init also reject empty ids and ids below 1 (the server answers 400 for both)? Left out to keep the change small; a follow-up would add `IDLimitError.noIDs` and `.invalidID`.
