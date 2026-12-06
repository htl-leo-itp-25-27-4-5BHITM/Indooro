## 0. Preconditions

- [ ] 0.1 Confirm `add-product-availability-and-relocation` (EP-44) is merged: `grep -n "by-ids" api/openapi/indooro-mobile.yaml` finds `/products/by-ids` and `grep -n "availabilityReason" api/openapi/indooro-mobile.yaml` finds the field. If not, stop; do not invent the contract.
- [ ] 0.2 Record the starting state: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (Linux builds only the portable targets) and `cd swift/indooro-EinkaeuferFinal && swift test` pass; note results in the PR description.
- [ ] 0.3 Check no other `swift` lane change is in progress on `ShoppingModels.swift`, `ShoppingListManager.swift`, `ShoppingFeatureViews.swift` (`docs/engineering/backlog.yaml`, EP-74, EP-75, EP-78). If one is, wait.
- [ ] 0.4 Check how `Packages/IndooroKit/Sources/IndooroNetworking/openapi.yaml` is kept in line with `api/openapi/indooro-mobile.yaml` (script or manual copy) and whether the generated `Components.Schemas.Product` must carry the two new fields; adapt task 4.3 to the result. (Lokal: macOS/Xcode for the generator build.)
- [ ] 0.5 Create branch `eng/add-shopper-list-refresh-by-ids` from `eng/integration`.

## 1. Tests first: models

- [ ] 1.1 `Packages/IndooroKit/Tests/IndooroModelsTests/ProductAvailabilityDecodingTests.swift`: product JSON without the fields, with known values, with `"PAUSED"`, with a number as value, with `null`; encode of a product without availability has exactly the keys `id`, `name`, `price`, `layoutCode`; `Product(id:name:price:layoutCode:)` still compiles. Expected to fail until 2.1.
- [ ] 1.2 Extend `ShoppingListDecodingTests.swift`: stored item without the four new keys decodes as available; item with the keys round-trips; encoded available item has no new keys.
- [ ] 1.3 `ShoppingListRefreshTests.swift`: `productIDs` (open only, distinct, ascending, free-text excluded, empty list), `batches` (0, 1, 100, 101, 230 ids), every table row of design decision 3 including relocation chain (relocated twice, relocated to the place it already has, back to available), `updatedAt` unchanged when nothing changed but `availabilityCheckedAt` set, item no longer open at apply time, absent product reported in `unknownProductIDs`, repeated id in the answer (first wins), blank answered `layoutCode` keeps the stored place, `isDue` (never checked, 299 s, 301 s, mixed items).
- [ ] 1.4 `ShoppingRouteAvailabilityTests.swift`: `ShoppingItemRouting.partition`, `ShoppingListItem.isRoutable`, `ShoppingRouteSnapshot` with `unavailableItems` (default empty keeps existing initialiser calls valid, `unavailableProductCount`, `progressFraction` 1 when only unavailable items remain, `remainingProductCount` excludes them), `ShoppingItemNotice` texts and VoiceOver labels for the four cases (no layout code in any text).

## 2. Model implementation (Linux)

- [ ] 2.1 `IndooroModels/ProductAvailability.swift`: enums of design decision 1 with `init(wire:)`; `Product` gets the two optional fields, a default-valued initialiser and tolerant `init(from:)` / `encode(to:)` (keys only when set).
- [ ] 2.2 `IndooroModels/ShoppingModels.swift`: four optional item fields with `CodingKeys` and `decodeIfPresent`, `isRoutable`, `ShoppingRouteSnapshot.unavailableItems` (init parameter with default `[]`) and `unavailableProductCount`.
- [ ] 2.3 `IndooroModels/ShoppingListRefresh.swift`: `productIDs`, `batches`, `apply` (design decision 3, blank answered layout code keeps the stored one), `isDue`, `ShoppingItemRouting.partition`, `ShoppingItemNotice`.
- [ ] 2.4 Run `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test --filter IndooroModelsTests`; all of group 1 passes.

## 3. Tour: skip unavailable items (resolver)

- [ ] 3.1 (Lokal: macOS/Xcode) Test first in `MCindooroAppTests/ShoppingStopResolverTests.swift` (new file): layout with three shelves, three open items, one unavailable: two stops, `unavailableItems` has the item, `unresolvedItems` empty, `totalProductCount` and `totalStopCount` exclude it (a shelf with only unavailable items is not counted); relocated item grouped at its new shelf.
- [ ] 3.2 (Lokal: macOS/Xcode) `ShoppingStopResolver.resolve` in `indooroApp/Managers/ShoppingListManager.swift` uses `ShoppingItemRouting.partition` before grouping; `ResolvedShoppingList` and `makeSnapshot` carry `unavailableItems`. `TourPlanner.swift` is not edited.
- [ ] 3.3 (Lokal: macOS/Xcode) Tour end: with only unavailable items left the session shows the finished state (existing path of `currentStop == nil`); check `markCurrentStopDone` and `skipCurrentStop` do not touch unavailable items.

## 4. Network and service

- [ ] 4.1 (Lokal: macOS/Xcode) Test first `Packages/IndooroKit/Tests/IndooroNetworkingTests/ProductsByIdsEndpointTests.swift`: path `/products/by-ids`, `ids=3,7` for input `[7,3,3]`, `storeId` and `storeCode` order and trimming as `ProductCollectionEndpoint`, more than 100 ids trapped by a precondition in the initialiser (callers batch), method GET, interactive-read retry policy.
- [ ] 4.2 (Lokal: macOS/Xcode) `IndooroNetworking/ProductsByIdsEndpoint.swift` (`Response = RawJSON`, timeout 10 s).
- [ ] 4.3 (Lokal: macOS/Xcode) Contract copy per task 0.4 (`IndooroNetworking/openapi.yaml`) and the generated type decode test in `GeneratedContractDecodingTests.swift` for a product with the two fields.
- [ ] 4.4 (Lokal: macOS/Xcode) Test first `MCindooroAppTests/ShoppingListRefreshServiceTests.swift` with a stub client: throttle, two batches in sequence, generation discard, store changed, 404 changes nothing and sets no check date, partial batch failure keeps earlier results, replan only when `changedItemIDs` is not empty and a tour is active.
- [ ] 4.5 (Lokal: macOS/Xcode) `indooroApp/Managers/ShoppingListRefreshService.swift` and one mutation entry in `ShoppingListManager` (`applyRefresh(_:to:)`, persists once through `mutateList`); decode with the lossy product decoder (`ProductSearchStore.decodeProducts`).
- [ ] 4.6 (Lokal: macOS/Xcode) Triggers: list screen `onAppear`, `startSession`, `scenePhase == .active` during a tour (`ContentView.swift`).

## 5. UI

- [ ] 5.1 (Lokal: macOS/Xcode) Notice line on list row and stop card from `ShoppingItemNotice`, VoiceOver label, no colour-only signal (`ShoppingFeatureViews.swift`).
- [ ] 5.2 (Lokal: macOS/Xcode) Section "Nicht verfügbar" in list and tour view; list row subtitle "n offen, m nicht verfügbar" when m > 0 (`ShoppingFeatureViews.swift`, line of `openItemCount`).
- [ ] 5.3 (Lokal: macOS/Xcode) Transfer views: no change expected; confirm `.indoorolist` export does not contain the new keys (`TransferPackageTests`).
- [ ] 5.4 (Mensch: Team-Entscheid) Answer open questions 1 to 3 of `design.md` before enabling the triggers by default; the defaults in design decision 5 (300 s, three triggers) apply until the team decides otherwise.

## 6. Final verification

- [ ] 6.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` and `cd swift/indooro-EinkaeuferFinal && swift test` pass on Linux.
- [ ] 6.2 (Lokal: macOS/Xcode) `xcodebuild test` for `MCindooroApp` including the new test files; simulator check of the three states (relocated, unavailable, back available) against a stubbed backend.
- [ ] 6.3 `npx -y @fission-ai/openspec@1.3.1 validate add-shopper-list-refresh-by-ids --strict` passes.
- [ ] 6.4 Do not archive the change before the `(Lokal)` and `(Mensch)` tasks are done by a human.
