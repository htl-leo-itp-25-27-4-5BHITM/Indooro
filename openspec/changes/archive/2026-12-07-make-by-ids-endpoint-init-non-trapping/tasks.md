## 0. Preconditions

- [x] 0.1 Confirm EP-79 is merged: `grep -n "ProductsByIdsEndpoint" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift` prints the struct. If not, stop.
- [x] 0.2 Confirm the problem exists: `grep -n "precondition(distinct.count" swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift` prints one line. If it is gone, stop.
- [x] 0.3 List the call sites: `grep -rn "ProductsByIdsEndpoint(" swift --include=*.swift`. Expected: only `ProductsByIdsEndpointTests.swift`, plus the app adapter if EP-79 task 4.5b has landed (then it needs `try`).
- [x] 0.4 Create branch `eng/make-by-ids-endpoint-init-non-trapping` from `eng/integration`.

## 1. Tests first

- [x] 1.1 (Lokal: macOS/Xcode) In `Packages/IndooroKit/Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift` add, one per scenario of the spec: `testHundredAndOneDistinctIdsThrow` (`XCTAssertThrowsError(try ProductsByIdsEndpoint(ids: Array(1...101)))`, error equals `.tooManyIDs(count: 101, max: 100)`), `testDuplicatesDoNotCountTwice` (150 entries, 100 distinct: no throw, query `ids=` with the 100 values ascending), `testCountIsMeasuredOnDistinctIds` (e.g. `Array(1...101) + [1, 2]` reports `count: 101`), `testMaxIDsMatchesRefreshBatchSize` (`ProductsByIdsEndpoint.maxIDs == ShoppingListRefresh.batchSize` with `import IndooroModels`; add `"IndooroModels"` to the dependencies of `IndooroNetworkingTests` in `Package.swift`, the target lists only `IndooroNetworking` and `IndooroTestSupport` today). In der Cloud über CI ausgeführt: swift-tests run 751 (job 146450925636) grün, PR #553; Bestätigung lokal offen. Lokal auf macOS ausgeführt 2026-12-07 (Xcode 26.3, Swift 6.2.4): `swift test --filter ProductsByIdsEndpointTests` 9 Tests, 0 Fehler; PR #553.
- [x] 1.2 (Lokal: macOS/Xcode) Make the two existing tests that build the endpoint outside `try query(...)` compile: `testHundredIdsAreAccepted` and `testRetryPolicyAndTimeout` become `throws` and use `try ProductsByIdsEndpoint(...)` (the `query` helper already throws and the other three tests already wrap the construction in `try query(...)`). Assertions stay unchanged. In der Cloud über CI ausgeführt: swift-tests run 751 (job 146450925636) grün, PR #553; Bestätigung lokal offen. Lokal auf macOS ausgeführt 2026-12-07 (Xcode 26.3, Swift 6.2.4): `swift test --filter ProductsByIdsEndpointTests` 9 Tests, 0 Fehler; PR #553.
- [x] 1.3 Record in the PR that these tests cannot run on Linux (`IndooroNetworking` is Apple-only) and that the red state is the compile error of the missing `IDLimitError` plus the `try` on a non-throwing init, shown by the macOS job of the first non-draft run.

## 2. Implementation

- [x] 2.1 (Lokal: macOS/Xcode) `Packages/IndooroKit/Sources/IndooroNetworking/ProductEndpoints.swift`: add nested `public enum IDLimitError: Error, Equatable, Sendable { case tooManyIDs(count: Int, max: Int) }` to `ProductsByIdsEndpoint`; make `init(ids:storeID:storeCode:)` `throws`; replace the `precondition` by `guard distinct.count <= Self.maxIDs else { throw IDLimitError.tooManyIDs(count: distinct.count, max: Self.maxIDs) }`; update the doc comment (no "callers batch" trap wording; say the init throws and callers batch with `ShoppingListRefresh.batches`). No other line of the file changes. In der Cloud über CI ausgeführt: swift-tests run 751 (job 146450925636) grün, PR #553; Bestätigung lokal offen. Lokal auf macOS ausgeführt 2026-12-07 (Xcode 26.3, Swift 6.2.4): `swift test --filter ProductsByIdsEndpointTests` 9 Tests, 0 Fehler; PR #553.
- [x] 2.2 If EP-79 task 4.5b (app adapter) exists on the base, add `try` at its call and let the error propagate to the coordinator's existing failure path (a failed `fetchProducts` is silent per EP-79). Otherwise nothing to do.

## 3. Verification

- [x] 3.1 Linux regression (cloud, portable targets unchanged): `docker run --rm -v "$PWD":/src -w /src/swift/indooro-EinkaeuferFinal/Packages/IndooroKit swift:6.2-noble swift test --scratch-path /tmp/build` stays green with the same executed-test count as the base.
- [x] 3.2 CI-provable: mark the PR ready for review once, then the job `swift-tests` of `.github/workflows/ios.yaml` (macOS, `swift test` in `Packages/IndooroKit`) runs `IndooroNetworkingTests`. Tick this task with the run number when the job is green on the last head (routine section 3e). Green: swift-tests run 751 (run 47765914192, job 146450925636) on 8096e719, ProductsByIdsEndpointTests 9/9 passed incl. the 4 new tests.
- [x] 3.3 `git diff --stat origin/eng/integration...HEAD`: only `ProductEndpoints.swift`, `ProductsByIdsEndpointTests.swift`, `Package.swift` (one dependency token) and, only if task 2.2 applied, the app adapter file; nothing under `backend/` or `api/`.
- [x] 3.4 `npx -y @fission-ai/openspec@1.3.1 validate make-by-ids-endpoint-init-non-trapping --strict` and `validate --all --strict`.

## 4. Handoff

- [x] 4.1 PR description with the fixed sections of the guide; list tasks 1.x and 2.x as macOS-only and name the CI run that proved them. — erledigt durch Merge (Abschluss 2026-12-07)
