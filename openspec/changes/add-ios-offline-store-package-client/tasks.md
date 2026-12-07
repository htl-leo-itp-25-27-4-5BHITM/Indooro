## 0. Preconditions

- [x] 0.1 Hard dependency: `add-offline-store-package` (EP-41) is merged into `eng/integration`. Check: `ls backend/indooro_server/src/main/java/at/htl/resource/mobile/MobileOfflinePackageResource.java` and `grep -n "offline-package" openspec/specs/shared-api/openapi.yaml` find the routes and `grep -n "add-offline-store-package" docs/engineering/backlog.yaml` shows `merged` or `merged-open-human-tasks`. Otherwise stop (wire format unverified).
- [x] 0.2 Re-read the merged EP-41 code against design D2: manifest fields, part names, the version formula (`OfflinePackageBuilder`), the `Retry-After` header, the catalogue field names and whether `price` can be `null`. Record deviations in the PR description and fix `design.md` and the spec before coding.
- [x] 0.3 Create branch `eng/add-ios-offline-store-package-client` from `eng/integration`; lane check: no other `swift`-lane change in progress (`docs/engineering/backlog.yaml`); list open PRs with `gh api 'repos/htl-leo-itp-25-27-4-5bhitm/indooro/pulls?state=open&per_page=100' --jq '.[] | {number,title}'` and check those touching `Package.swift`, `BeaconManager.swift`, `ProductSearchStore.swift` (EP-75, EP-76, EP-79 edit shared files; whoever merges second rebases).
- [x] 0.4 Baseline: `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test 2>&1 | tail -5` (Linux or `(Lokal: macOS/Xcode)`); paste the counts into the PR description. Measure the size of the real catalogue and layout part from a local backend if one is available (otherwise keep EP-41's estimate and say so).

## 1. Portable core, tests first (Linux)

- [x] 1.1 Create `Packages/IndooroKit/Tests/IndooroOfflinePackageTests/OfflineSHA256Tests.swift`: NIST vectors (empty, `abc`, the 448-bit message, one million `a`), block-boundary lengths 55, 56, 63, 64, 65, determinism. Expected to fail.
- [x] 1.2 Create `OfflineManifestTests.swift`: every scenario of "The manifest is validated before any download" (format, store id case-insensitive, missing or duplicate part, bad hex, wrong `packageVersion`, extra unknown part ignored) with fixtures built by a test helper that computes versions from bytes.
- [x] 1.3 Create `OfflineCatalogueTests.swift`: decoding with dropped products and counts, `null` price, unknown keys; `OfflineCatalogueSearch`: every scenario of "Offline product search ..." (ranking, umlaut and `ß`, compound word, empty query, limit, prefix lookup `310` versus `3100`, determinism over 1000 shuffled inputs).
- [x] 1.4 Create `OfflinePackageStoreTests.swift` (temporary directory root): replace as a set, interrupted staging is cleaned, corrupt file discards the set, missing `meta.json` gives unknown time, eviction of the oldest of six, the store being replaced is not evicted, backup exclusion flag set (skipped on Linux if unsupported).
- [x] 1.5 Create `OfflinePackageSyncServiceTests.swift` with a `FakeOfflineTransport` (scripted answers, request log) and a fixed clock: every scenario of the requirements "stored only as a verified set", "Version drift", "Failures are silent": unchanged package (0 part requests), only-changed part, wrong hash then success, 3 attempts then inconsistent, 404, 503 with `Retry-After`, transport failure, unreadable part, concurrent calls share one run, stored set unchanged after every failure (compare directory bytes).
- [x] 1.6 Create `OfflineScheduleTests.swift` (15 minute minimum, `Retry-After`, per store), `OfflineLayoutChoiceTests.swift` (three scenarios of the layout requirement and the invalid or missing cases), `OfflineStandTextTests.swift` (known time in two time zones, unknown, truncated line) and `OfflineSourceScanTests.swift` (no forbidden import, at least 6 source files scanned so the scan cannot pass on an empty list).
- [x] 1.7 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests 2>&1 | tail -20` fails only because the types are missing.

## 2. Core implementation (Linux)

- [x] 2.1 `Package.swift`: add the library `IndooroOfflinePackage` to `portableProducts`, the target (dependency `IndooroModels`) and the test target `IndooroOfflinePackageTests` to `portableTargets`; no change to the `coreOnly` logic.
- [x] 2.2 Create `Sources/IndooroOfflinePackage/OfflineSHA256.swift` and `OfflineHasher.swift` (D3); tests of 1.1 pass.
- [x] 2.3 Create `OfflineManifest.swift` (wire types, validator, `OfflinePart`), `OfflineCataloguePart.swift` (`OfflineProduct`, decoding with counts); tests of 1.2 and the decoding part of 1.3 pass.
- [x] 2.4 Create `OfflineCatalogueSearch.swift` (D8); tests of 1.3 pass.
- [x] 2.5 Create `OfflinePackageStore.swift` (D6; protocol `OfflinePackageFileSystem` only if needed for failure injection, default `FileManager`); tests of 1.4 pass.
- [x] 2.6 Create `OfflinePackageTransport.swift` (protocol and `OfflineTransportError`), `OfflinePackageSyncService.swift` (D5), `OfflineSyncSchedule.swift` (D10); tests of 1.5 and 1.6 (schedule) pass.
- [x] 2.7 Create `OfflineLayoutChoice.swift`, `OfflineStandText.swift`, `OfflinePackageText.swift` (all German strings of the spec in one file); tests of 1.6 pass.
- [x] 2.8 `swift test --filter IndooroOfflinePackageTests` passes, then `swift test` for the whole package, then twice more in separate processes (`swift test --skip-build --filter IndooroOfflinePackageTests`). Record the new test count; the Linux job requires at least 200 executed tests (`.github/workflows/swift-linux.yaml`) and this only adds.
- [x] 2.9 `git diff origin/eng/integration --stat -- swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroModels swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation` is empty.

## 3. Networking adapter (Lokal: macOS/Xcode)

- [ ] 3.1 (Lokal: macOS/Xcode) Tests first in `Tests/IndooroNetworkingTests/OfflinePackageEndpointTests.swift` (copy the stub pattern of `StubURLProtocol.swift` in that folder): path with the lowercase store UUID for manifest and the three parts, method GET, no body, no extra header, 404 and 503 (with and without `Retry-After`), timeout and offline map to the core transport errors, bytes are passed through unchanged.
- [ ] 3.2 (Lokal: macOS/Xcode) Create `Sources/IndooroNetworking/OfflinePackageEndpoints.swift` (`OfflinePackageManifestEndpoint`, `OfflinePackagePartEndpoint`, both `RawJSON`, timeout 30 s, `RetryPolicy.none` because the engine owns retries) and `APIClientOfflinePackageTransport`. `APIError.http(status:message:)` carries no response headers (checked in `APIError.swift`), so the transport reports `serverBusy(retryAfter: 30)`, the fixed value of EP-41 design decision 8; do not change `APIClient.swift` or `APIError.swift` in this change.
- [ ] 3.3 (Lokal: macOS/Xcode) Add an Apple-only test that compares `OfflineSHA256` with CryptoKit on 100 random inputs, and the wire contract test of design D11 (fixtures decoded with the generated `Components.Schemas` and with the hand-written types, field by field).
- [ ] 3.4 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift test` (full set) passes.

## 4. App wiring (Lokal: macOS/Xcode)

- [ ] 4.1 (Lokal: macOS/Xcode) Tests first in `MCindooroAppTests`: `OfflinePackageCoordinatorTests` (fake transport; sync after a server layout was applied; not for the default layout; not for a store that is no longer active when the result arrives; schedule honoured), `ProductSearchStoreOfflineTests` (offline fallback only for connectivity errors and 502/503/504, online result wins, 400 keeps the error text, label and counts), `BeaconManagerOfflineLayoutTests` (choice between package and cache, description text).
- [ ] 4.2 (Lokal: macOS/Xcode) Create `indooroApp/Managers/OfflinePackageCoordinator.swift` (`@MainActor`; owns the sync service with the `APIClient` transport and the store under Application Support; `cleanUp()` at start); edit `indooroApp/Managers/BeaconManager.swift` (after a server store layout is applied call the coordinator; `applyOfflineStoreLayoutIfAvailable` uses `OfflineLayoutChoice` and passes the package bytes to the existing `applyOfflineStoreLayout`; description from `OfflineStandText`), edit `indooroApp/Views/Main/ContentView.swift` (scene phase `active` trigger next to the existing handlers; no other change).
- [ ] 4.3 (Lokal: macOS/Xcode) Edit `indooroApp/Managers/ProductSearchStore.swift` (offline fallback in `load`, `isOfflineResult`, `offlineStandText`, `excludedWithoutPriceCount`; online path and `retry` unchanged) and `indooroApp/Views/Components/ProductSearchFeedback.swift` (label lines, incomplete-catalogue line, VoiceOver reads the same text, existing design tokens, no new colour).
- [ ] 4.4 (Lokal: macOS/Xcode) Add the new files to `MCindooroApp.xcodeproj` (File > Add Files in Xcode, not by hand-editing `project.pbxproj`; check `grep -c PBXFileSystemSynchronizedRootGroup MCindooroApp.xcodeproj/project.pbxproj` first, the app target may pick files up automatically).
- [ ] 4.5 (Lokal: macOS/Xcode) `cd swift/indooro-EinkaeuferFinal && xcodebuild test -project MCindooroApp.xcodeproj -scheme MCindooroApp -destination 'platform=iOS Simulator,name=iPhone 16 Pro' -skipPackagePluginValidation CODE_SIGNING_ALLOWED=NO` (scheme and device from `xcodebuild -list` and `TESTING.md`), then `swift test` in the root package. Existing tests, including `ProductSearchStoreTests.testOfflineShowsConnectionTextWithoutRetry`, pass unedited (the test has no package, so the old text stays).
- [ ] 4.6 (Lokal: macOS/Xcode) `grep -rn "offline-package\|OfflinePackage" swift/indooro-EinkaeuferFinal/indooroApp --include=*.swift | grep -i "log\|print\|NSLog"` shows no line that logs a product name or the catalogue content.

## 5. Contract (own small group, after EP-41 is merged)

- [x] 5.1 Check that no other change holds the contract lane (`docs/engineering/backlog.yaml`; open PRs touching `api/openapi` or `shared-api/openapi.yaml` via the `gh api` command of 0.3).
- [x] 5.2 `openspec/specs/shared-api/openapi.yaml`: set `x-indooro-consumers: [ios]` on `getOfflinePackageManifest` and `getOfflinePackagePart` (EP-41 task 4.1 created them with `[none]`); then `npm run contract:types` and `npm run contract:check` at the repo root; commit the regenerated `api/openapi/indooro-mobile.yaml` (symlinked as `IndooroNetworking/openapi.yaml`) and generated types only if the generator output changed.

## 6. Documentation and human tasks

- [x] 6.1 `swift/indooro-EinkaeuferFinal/TESTING.md`: one short paragraph naming the new Linux tests, the SHA-256 vectors and the offline behaviour check.
- [ ] 6.2 (Gerät: iPhone) Optional: install, open a store online, wait for the sync, enable flight mode, restart the app: the store opens with "Offline-Paket vom ...", search finds products, a list routes to shelves. Not claimed by the routine.
- [ ] 6.3 (Mensch: Team) Answer the open questions of `design.md` (which stores, Wi-Fi only, interval, label threshold, optional price) and review the German texts of `OfflinePackageText.swift`.

## 7. Final verification

- [x] 7.1 `cd swift/indooro-EinkaeuferFinal/Packages/IndooroKit && swift build --build-tests && swift test` passes on Linux.
- [x] 7.2 `git diff origin/eng/integration --stat` lists only the files of `proposal.md` Impact; no backend file, no `LayoutRepository.swift`, `StoreDetectionService.swift`, `Endpoint.swift`.
- [x] 7.3 `npx -y @fission-ai/openspec@1.3.1 validate add-ios-offline-store-package-client --strict` and `validate --all --strict` pass.
- [x] 7.4 Update `docs/engineering/backlog.yaml` (`status: in-progress`, then `merged` or `merged-open-human-tasks` in the merge PR) per the routine. — erledigt durch Merge (Abschluss 2026-12-07)
