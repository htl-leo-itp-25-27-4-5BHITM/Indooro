## Why

`add-anonymous-path-analytics` (EP-46) defines a backend route `POST /api/mobile/path-analytics/stores/{storeId}/walks` that takes one finished walk as an unordered set of 1 m cells and nothing else. Its proposal explicitly leaves the producer out ("any iOS code" is not in that change; "Until it exists the endpoint receives no data"). Without an app-side collector the endpoint and the store heat map stay empty. The collector is also the half of the system where privacy is decided first: what the app remembers, for how long, and what leaves the phone.

Evidence (verified in the code base):

- The position the app shows is `PositioningTick.projectedPoint` (`SIMD2<Float>`, map metres, 1 unit = 1 m, origin top left; `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroNavigation/PositioningPipeline.swift`), published by `BeaconManager.publish(_:)` (`indooroApp/Managers/BeaconManager.swift`). The grid of a store is `layout.gridSize` (`GridSize.width/height: Double`, `IndooroModels/LayoutData.swift`); `IndoorGraphBuilder` uses `gridWidth x gridHeight` integer cells with node id `y * gridWidth + x` and the cell centre `(x + 0.5, y + 0.5)`, the same frame as the spatial model (AD-4, `spatial/README.md`: `cols = floor(width)`, `rows = floor(height)`, cell `(i, j)` covers `[i, i+1) x [j, j+1)`).
- The only telemetry the app sends today is `UpsellEventEndpoint` (`IndooroNetworking/UpsellEndpoints.swift`, `POST /mobile/upsell/events`, fire and forget through `APIClient.fire`). The app already keeps a file recorder of positions (`indooroApp/Utilities/NavigationRecorder.swift`) for field work; the collector must never read from or write to it.
- `APIClient` (actor) uses `URLSession(configuration: environment.makeSessionConfiguration())`, which is `URLSessionConfiguration.default` (shared cookie store, URL cache). `authorization` is nil in all builds. A path upload should not share cookie or cache state with the rest of the app; this change specifies a dedicated ephemeral session.
- Opt-in settings today are `@AppStorage` flags (`SettingsSheet.swift`, `ContentView.swift`: `IndooroIntroductionCompleted`). There is no analytics consent flag.
- The server rules the client must mirror are in `openspec/changes/add-anonymous-path-analytics/design.md` D1: body only `{"cells": [[x, y], ...]}`, integer cells inside the current layout grid, 3 to 2000 distinct cells, unknown JSON properties answered with 400, response `202` without body, rate limit 30 per 600 s per address, body at most 32 KiB.

## What Changes

- New portable Swift target `IndooroPathAnalytics` in `Packages/IndooroKit` (Foundation only, builds and tests on Linux) with pure types:
  - `PathCell`, `PathGrid` (grid from `GridSize`, point to cell, bounds),
  - `PathWalkCollector` (in-memory cell set of the current walk, hard opt-in gate, idle timeout, store and grid binding, discard on opt-out, no persistence),
  - `PathWalkPayload` (validated, sorted, exactly one JSON key `cells`),
  - `PathSendPolicy` (one attempt, random send delay, no retry, no queue).
- App wiring `(Lokal: macOS/Xcode)`: an opt-in switch in `SettingsSheet`, a collector instance owned by `BeaconManager` fed from `publish(_:)`, a dedicated ephemeral `APIClient` and a new `PathWalkEndpoint` in `IndooroNetworking`, a feature flag that stays off until EP-46 is deployed and TD-14 is answered.
- Privacy tests that run on Linux: no field other than `cells` can be encoded, no cell order leaks (payload sorted), nothing is written to disk or logged by the target (a source scan test), opt-out and store change discard the set, nothing is sent without opt-in.
- A short technical data description for the in-app text and for the privacy notice owners: `docs/pilot-readiness/operations/PATH_ANALYTICS_APP.md` (what is collected, in memory only, what is sent; no legal text).

## Capabilities

- New: `path-analytics-collector`.
- Related, not modified: `path-analytics` (EP-46, server side; the wire format is defined there and consumed here), `mobile-positioning-navigation` and `ios-client-architecture` (read only: the tick and the package layout).

## Team decision (no new question)

The question whether any data from shopper devices may reach the backend, and whether opt-in or a notice is needed, is the existing team decision `TD-14` (blocks EP-46, privacy and legal). This change does not ask it again: it is `blocked-team` and references `TD-14`. `backlog.yaml` extends `blocks` of TD-14 with EP-76; no new `TD-` entry is added. The queue idea and the task of the owner of this program fix opt-in as the design: the collector is OFF by default and sends nothing until the person switches it on. Whether opt-in is sufficient, or whether more (notice, legal basis) is required, stays with TD-14. Implementation MUST NOT start before TD-14 is answered and EP-46 is merged.

## Impact

- New: `swift/indooro-EinkaeuferFinal/Packages/IndooroKit/Sources/IndooroPathAnalytics/*.swift`, `Tests/IndooroPathAnalyticsTests/*.swift`, `docs/pilot-readiness/operations/PATH_ANALYTICS_APP.md`. Local only: `Sources/IndooroNetworking/PathAnalyticsEndpoints.swift` and its test in `Tests/IndooroNetworkingTests`.
- Edited shared files (lane `swift`, one writing session at a time): `Packages/IndooroKit/Package.swift` (a new target, test target and product in `portableProducts`/`portableTargets`; also edited by EP-01 and EP-05), `swift/indooro-EinkaeuferFinal/TESTING.md`, `.github/workflows/swift-linux.yaml` comment only if the target list is named there (lane `ci`: not edited here; the existing `swift test` over the portable set already picks the new target up). Local: `indooroApp/Managers/BeaconManager.swift` (one call in `publish(_:)`, shared with EP-04, EP-05, EP-07, EP-34), `indooroApp/Views/Main/SettingsSheet.swift`, `indooroApp/App/AppEnvironment.swift` (flag), `indooroApp/Info.plist` (flag, default off), `indooroApp/Localizable.xcstrings`.
- No backend, OpenAPI, migration or contract change. The request body is hand-written like the other upsell bodies (`init(body:)`); switching to a generated type is left to the contract lane after EP-46 published the operation.
- Dependencies by id: EP-46 `add-anonymous-path-analytics` (hard: the route, the limits and the wire format; also TD-14). Soft: EP-05 (the tick API as merged), EP-34 `add-positioning-quality-indicator` (if merged, the collector may require a minimum quality grade instead of `isTrusted`; not needed). EP-47 (data inventory) may list the in-memory cell set.
- Cloud class 2: the whole core and its tests run on Linux; the Xcode build, the settings switch, the ephemeral session test and a walk with a real iPhone are local (tagged in `tasks.md`).
- Not in this change: the server (EP-46), the admin heat map page, any device or installation identifier, any timestamp, order, speed, dwell or product data in the upload, disk persistence or offline queue of walks, retry after a failed upload, background upload, Android, legal texts (privacy notice, consent wording, legal basis; team task under TD-14), any claim that the data is anonymous in the legal sense, any claim about accuracy of the cells (they come from an estimated position and are provisional).
