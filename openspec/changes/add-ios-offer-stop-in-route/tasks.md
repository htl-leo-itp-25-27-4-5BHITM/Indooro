## 0. Preconditions

- [x] 0.1 Hard dependency: `add-offers-and-promotion-placements` (EP-45) is merged into `eng/integration`. Check: `ls backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileOfferResource.java` and `grep -n "/offers" openspec/specs/shared-api/openapi.yaml` find the mobile route; `grep -n "add-offers-and-promotion-placements" docs/engineering/backlog.yaml` shows `merged` or `merged-open-human-tasks`. Otherwise stop.
- [x] 0.2 Re-read the merged EP-45 mobile code and OpenAPI against design D2 to D5: JSON types of `id`, `shelfElementId` (string or number), prices (number or string), the operation id, the field names of `placement`, `routeStop`, `date`, `validTo`, the limits. Record deviations in the PR description and correct `design.md`, the spec and tasks 1.x before coding.
- [x] 0.3 Create branch `eng/add-ios-offer-stop-in-route` from `eng/integration`. Lane check: no other `swift`-lane change in progress (`docs/engineering/backlog.yaml`); list open PRs with `gh api 'repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open&per_page=100' --jq '.[] | {number,title}'` and check those touching `ShoppingModels.swift`, `ShoppingListManager.swift`, `ShoppingFeatureViews.swift` (EP-75, EP-79, EP-78 edit them; whoever merges second rebases).
- [x] 0.4 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (Linux or `(Lokal: macOS/Xcode)`); paste the counts into the PR description.

## 1. Models and rules, tests first (Linux)

- [x] 1.1 Create `Packages/IndooroKit/Tests/IndooroModelsTests/StoreOfferDecodingTests.swift`: every scenario of "Offers are decoded tolerantly" (valid offer, impossible date `2026-02-30`, bad price, blank label, unknown key, missing optional fields, 201 offers read as 200, decimal string price accepted), fixtures copied from the EP-45 OpenAPI examples.
- [x] 1.2 Create `OfferStopRulesTests.swift`: every scenario of "An offer can become a stop ..." (offered, no route stop, no placement, place not in layout with a layout built from `LayoutElement` values, already added open versus done, limit 5, determinism), plus `OfferValidityTests` (`hasEnded` on the last valid day at 23:30 Vienna and the next day, winter and summer time) and `OfferCachePolicyTests` (same day, next day, 6 hour limit, time zone `Europe/Vienna`).
- [x] 1.3 Create `OfferItemCodingTests.swift`: `init(offer:)` field by field, old JSON without offer keys round trips without adding keys, new item round trips with the three keys, `.indoorolist` transfer of an offer item (check how `ShoppingTransferModels` maps items and that nothing crashes; offer fields are not carried), the offer item has no product id and is not selected by the refresh selection of EP-79 (`ShoppingListRefresh` ids; skip this assertion with a comment if EP-79 is not merged yet).
- [x] 1.4 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests 2>&1 | tail -20` fails only because the types are missing.

## 2. Implementation (Linux)

- [x] 2.1 Create `Sources/IndooroModels/StoreOffer.swift` (`StoreOffer`, `OfferPlacement`, `StoreOffersResponse` with `droppedCount`, `OfferValidity`, `OfferCachePolicy`; `Europe/Vienna` through `TimeZone(identifier:)`; no `DateFormatter` of the device locale), tests of 1.1 and the validity and cache tests of 1.2 pass.
- [x] 2.2 Create `Sources/IndooroModels/OfferStopRules.swift` (`StopDecision`, `NotOfferedReason`, `maxOpenOfferItems = 5` commented `// provisional`); tests of 1.2 pass.
- [x] 2.3 Edit `Sources/IndooroModels/ShoppingModels.swift`: three optional `var` fields `offerID`, `offerLabel`, `offerValidTo` with `decodeIfPresent` and encode-if-present (follow the pattern of the existing optional keys), `init(offer:now:)`; no change of the other initialisers; tests of 1.3 pass.
- [x] 2.4 `swift test --filter IndooroModelsTests` passes, then `swift test` for the whole package, then twice more in separate processes (`swift test --skip-build --filter IndooroModelsTests`).
- [x] 2.5 `git diff origin/eng/integration --stat -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` is empty (planner untouched).

## 3. Networking (Lokal: macOS/Xcode)

- [ ] 3.1 (Lokal: macOS/Xcode) Test first in `Tests/IndooroNetworkingTests/StoreOffersEndpointTests.swift` (stub pattern of `StubURLProtocol.swift` in that folder): path with the lowercase store UUID, GET, no body, no query, no `Authorization`, 404 and 503 map to `APIError.http`, bytes pass through.
- [ ] 3.2 (Lokal: macOS/Xcode) Create `Sources/IndooroNetworking/StoreOffersEndpoint.swift` (`RawJSON`, timeout 10 s, `RetryPolicy.idempotentRead`; do not edit `Endpoint.swift` or `APIClient.swift`).
- [ ] 3.3 (Lokal: macOS/Xcode) Wire contract test: decode the EP-45 OpenAPI example with the generated `Components.Schemas` type and with `StoreOffersResponse`, compare field by field (names, optionality). `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (full set) passes.

## 4. App (Lokal: macOS/Xcode)

- [ ] 4.1 (Lokal: macOS/Xcode) Tests first in `MCindooroAppTests/OffersCoordinatorTests.swift` (fake `APIClientProtocol` and clock): throttle 10 minutes, one request in flight, store change discards the answer, next day hides, 6 hour limit, 503 keeps the previous copy, no fetch for the default layout, triggers (layout applied, tour start, scene active). In `ShoppingListManagerTests` (or a new file): adding an offer item changes only the list, replans through `.listChanged` during an active tour, creates a stop at the offer shelf, completion of that stop marks the offer item done, progress counts include it.
- [ ] 4.2 (Lokal: macOS/Xcode) Create `indooroApp/Managers/OffersService.swift` and `OffersCoordinator.swift` (design D4); edit `BeaconManager.swift` (one call after a server store layout was applied) and `ContentView.swift` (scene phase `active`, tour start); add `ShoppingListManager.addOffer(_:to:)` (one method; uses `OfferStopRules.canBeStop` again before inserting, so a stale UI cannot add against the rules).
- [ ] 4.3 (Lokal: macOS/Xcode) Create `indooroApp/Views/Components/OfferCardView.swift` and `OfferTexts` (all German strings of design D6 in one place); edit `ShoppingFeatureViews.swift` (section "Aktionen in diesem Markt" in the list view and the tour preview, "Aktion: <label>" and "Aktion beendet" on offer items). Existing tokens, Dynamic Type wrapping, one accessibility element per card with the label of the spec, no markdown rendering of server text.
- [ ] 4.4 (Lokal: macOS/Xcode) Add the new files to `MCindooroApp.xcodeproj` (File > Add Files in Xcode; check `grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj` first). UI test identifiers `offersSection`, `offerAddStop` checked in `MCindooroAppUITests` with a stub API (launch argument as used by `UITestSupport`); screenshots at default and accessibility size as `XCTAttachment`.
- [ ] 4.5 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests pass unedited.
- [ ] 4.6 (Lokal: macOS/Xcode) `grep -rn "offer" swift/indooro-EinkaeuferFinal/indooroApp --include=*.swift -i | grep -i "log\|print\|NSLog"` shows no line that logs offer text or prices.

## 5. Contract (own small group, after EP-45 is merged)

- [x] 5.1 Check that no other change holds the contract lane (`docs/engineering/backlog.yaml`; open PRs touching `api/openapi` or `shared-api/openapi.yaml`, command of 0.3).
- [x] 5.2 `openspec/specs/shared-api/openapi.yaml`: add `ios` to `x-indooro-consumers` of the mobile offers operation (name from task 0.2); `npm run contract:types` and `npm run contract:check` at the repo root; commit the regenerated `api/openapi/indooro-mobile.yaml` and generated types only if the generator output changed. Done by verification, no edit needed: `listMobileStoreOffers` already has `x-indooro-consumers: [ios]` in `openspec/specs/shared-api/openapi.yaml` (set by EP-45) and in `api/openapi/indooro-mobile.yaml`; `ios-backend-integration` delta keeps the route list change.

## 6. Documentation and human tasks

- [x] 6.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph naming the new Linux tests and the offer UI checks.
- [ ] 6.2 (Gerät: iPhone + Beacons) Optional: with a test store that has one valid offer with a place, open the list, add the stop, start the tour and check that the route passes the offer shelf; end the offer on the server and check the note after the next fetch of a new list. Not claimed by the routine.
- [ ] 6.3 (Mensch: Team) Answer the open questions of `design.md` (limit of 5, detour display, auto removal, wording "Aktion", offers without a list) and review the German texts of `OfferTexts`; check price display against the legal price indication requirements (team task, not decided here).

## 7. Final verification

- [x] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux.
- [x] 7.2 `git diff origin/eng/integration --stat` lists only the files of `proposal.md` Impact; no `TourPlanner.swift`, `ShoppingStopResolver.resolve`, `Endpoint.swift`, backend file.
- [x] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate add-ios-offer-stop-in-route --strict` and `validate --all --strict` pass.
- [x] 7.4 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` or `merged-open-human-tasks` in the merge PR) per the routine.
