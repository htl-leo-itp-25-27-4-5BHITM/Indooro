## Context

Verified starting points:

- Server contract (EP-46, `openspec/changes/add-anonymous-path-analytics/design.md` D1, D2, D6): `POST /api/mobile/path-analytics/stores/{storeId}/walks`, body `{"cells": [[x, y], ...]}` with integer cells `0 <= x < floor(gridSize.width)`, `0 <= y < floor(gridSize.height)`, 3 to 2000 distinct cells, unknown properties rejected (400), answer `202` without body, 429 above 30 requests per 600 s per address, 413 above 32 KiB. The route is public (`/api/mobile/*`). The server keeps counters only.
- The estimated position of the app is `PositioningTick.projectedPoint: SIMD2<Float>?` in map metres (`PositioningPipeline.swift`), delivered to `BeaconManager.publish(_ tick:)` together with `confidence` and the derived `isTrusted` (trackingMode `.beacon`, projected point present, `confidence >= navigationConfig.confidence.lowThreshold`). A manual position (user taps the map) is not a tick and not a measurement.
- Grid frame: `GridSize` (`width`, `height`: `Double`), cells `floor(width) x floor(height)`, cell `(i, j)` covers `[i, i+1) x [j, j+1)` (AD-4; `IndoorGraphBuilder` builds the graph from `Int(...)` grid sizes). Layout JSON may carry fractional sizes; the server uses `floor` too.
- `Packages/IndooroKit/Package.swift` has `coreOnly` (true on Linux): `portableProducts` and `portableTargets` build there; `IndooroNetworking` (OpenAPI generator, `URLSession`, `os.Logger`) and `IndooroPositioning` do not. A Foundation-only target belongs in the portable set. `IndooroUpsell` is the pattern (small target, `Tests/IndooroUpsellTests`, tools 6.0 default language mode).
- `APIClient.fire` logs a failed best-effort request with `logger.error(... error.logLabel ...)`; the log label does not contain the body. `URLSessionConfiguration.default` shares cookies and the URL cache with other `URLSession`s of the app (`APIEnvironment.makeSessionConfiguration`).

## Goals / Non-Goals

Goals: send the server what EP-46 can accept and nothing more; keep the walk only in memory, only while the person has switched the feature on; make every privacy rule a pure function with a Linux test; make the feature impossible to enable by accident (default off, flag off until TD-14 and EP-46).

Non-goals: deciding TD-14; any identifier (device, install, user, session, token); any time information in the payload; offline queue or retry; background upload; the server; the admin page; legal texts; accuracy claims (cells come from an estimated position and may be wrong by metres; the heat map is "where the app believed the phone was").

## Decisions

### D1 New portable target `IndooroPathAnalytics`, Foundation only

Alternatives: files inside `IndooroNavigation` (rejected: that target is Swift 5 mode, shared by four other changes, and analytics does not belong into the positioning core; a separate target also lets the source-scan test (D8) cover the whole module); files in `indooroApp/` (rejected: not testable on Linux). The target depends on nothing (not even `IndooroModels`: it takes `Double` width and height and `Float` x and y, so there is no `simd` use). The app target links the product.

### D2 Cells from the displayed estimate, not from raw radio data

```swift
public struct PathCell: Hashable, Sendable, Comparable { public let x: Int; public let y: Int }   // order: x, then y
public struct PathGrid: Equatable, Sendable {
    public let cols: Int, rows: Int
    public init?(width: Double, height: Double)          // nil unless 1...1000 cols and rows (floor), finite
    public func cell(x: Float, y: Float) -> PathCell?    // floor; nil if not finite or outside [0,cols) x [0,rows)
}
```

`BeaconManager` passes `tick.projectedPoint` only when `isTrusted` is true. Untrusted ticks, manual positions and ticks without a point add nothing. Not used: `solvedPoint` (raw solver point, may lie inside a shelf), recorder data, any raw RSSI. Cell mapping is the AD-4 rule, so the cell index equals the node `y * cols + x` decomposition and the server accepts it for the same layout.

### D3 `PathWalkCollector`: one in-memory set, explicit state

```swift
public struct PathCollectorConfig: Sendable {          // every number provisional
    public var idleTimeoutSeconds: TimeInterval = 300   // no accepted cell for this long ends the walk
    public var maxWalkSeconds: TimeInterval = 4 * 3600  // hard end, a new walk may start
    public var minWalkSeconds: TimeInterval = 60        // shorter walks are discarded (presence ping)
    public var minCells = 3, maxCells = 2000            // mirror EP-46 D1; not configurable at runtime
}
public final class PathWalkCollector {                  // single owner, not thread-safe; the app calls it on one queue
    public init(config: PathCollectorConfig = .init())
    public var isOptedIn: Bool { get }                  // default false
    public func setOptIn(_ on: Bool)                    // false: discard the set at once
    public func bind(storeId: UUID, grid: PathGrid?)    // different store or grid: finish nothing, discard the set
    public func observe(x: Float, y: Float, at time: TimeInterval) -> PathWalkSubmission?
    public func finish(at time: TimeInterval) -> PathWalkSubmission?   // store left, app to background, tour end
    public func discard()
}
public struct PathWalkSubmission: Equatable, Sendable { public let storeId: UUID; public let payload: PathWalkPayload }
```

Rules: nothing is stored while `isOptedIn` is false or no grid is bound. `observe` adds the cell of `(x, y)` to a `Set<PathCell>` and remembers only the time of the first and of the last accepted cell (two numbers, needed for the timeouts, never sent). A call whose time is more than `idleTimeoutSeconds` after the last accepted cell, or more than `maxWalkSeconds` after the first, first finishes the old walk (its submission is returned) and then starts a new one with this cell. When the set holds `maxCells` cells, further new cells are ignored (the walk is not cut off, to avoid a hard boundary). `finish` returns a submission only if `distinct >= minCells` and `last - first >= minWalkSeconds`; in every case the set and the two times are cleared. `time` must be non-decreasing; a smaller value is treated as equal to the last one (clock jumps never reorder). The type has no file, defaults, log or network call (D8).

Alternatives: one request per cell or per minute (rejected by EP-46 D1: linkable by arrival time); keep several walks until the end of the day and send them together (rejected: a longer-lived in-memory track, and a batch has no server route); a walk per shopping tour (rejected: tours are optional, a person walking without a list would never contribute, and the tour id is app state that must not influence the upload).

### D4 When a walk ends (app wiring, local)

`BeaconManager` calls `finish` when: the active layout store is left or cleared (`activeLayoutStore = nil` sites), the store changes, the tour is stopped (`NavigationSession.stopTour`), the app resigns active (scene phase `.background`), the position is lost for good (idle timeout inside the collector), and the person switches the option off (then `discard`, not `finish`). The submission returned by any of them is handed to the sender (D6). Which of these call sites exist and their exact names are to be re-verified in task 0.4.

### D5 Payload: one key, sorted, no order

```swift
public struct PathWalkPayload: Equatable, Sendable {
    public let cells: [PathCell]                        // sorted by (x, y), distinct, 3...2000
    public init?(cells: Set<PathCell>)                  // nil if out of range
    public func jsonData() -> Data                      // {"cells":[[x,y],...]} written by hand
}
```

`jsonData` writes the bytes itself (`{"cells":[[1,2],[1,3]]}`), not through a generic `Encodable` of a struct that could later gain fields; a test decodes the output and asserts the key set is exactly `["cells"]`. Sorting removes the visiting order (the server also discards it, but the bytes leave the phone first). The endpoint takes `Data`-backed `Encodable` (a tiny `RawJSONBody` wrapper) so the bytes are sent unchanged.

### D6 Sending: one attempt, random delay, no queue

`PathSendPolicy.delay(using: inout some RandomNumberGenerator) -> TimeInterval` returns a uniform value in `0...maxDelaySeconds` (default 120, provisional). The delay decouples the request time from the moment the person left the store, so the arrival time on the server is a weaker hint. The app sends once (`RetryPolicy.none`, timeout 5 s), ignores every answer and every failure, and keeps nothing after the call: the pending payload lives only in the delayed task. If the app is killed or the delay is cut short by the system, the walk is lost, by design. No retry on 429, 5xx or network error (a retry would also double count). A walk is never sent twice: the submission is consumed by the sender.

Alternatives: persist pending walks and send at next launch (rejected: a walk on disk is a track at rest and a timing link); background `URLSession` (rejected: survives app termination, so the payload would be persisted by the system).

### D7 Transport hygiene (local)

A dedicated `APIClient` built with an ephemeral `URLSessionConfiguration` (`.ephemeral`, `httpShouldSetCookies = false`, `urlCache = nil`, no `httpAdditionalHeaders` beyond `Content-Type` and `Accept`) and `authorization: nil`. New `PathWalkEndpoint` in `IndooroNetworking/PathAnalyticsEndpoints.swift`: `POST /mobile/path-analytics/stores/{storeId}/walks` with the store id percent-encoded as other endpoints do, `Response = EmptyResponse`, `retry = .none`, `timeout = .seconds(5)`. The client IP address and the default `User-Agent` of the system HTTP stack still reach the server; the server uses the address in memory for the rate limit only (EP-46 D6). That residual network-level exposure is stated in `PATH_ANALYTICS_APP.md` and is part of TD-14.

### D8 In memory only, nothing logged

The target imports only `Foundation` and uses none of `FileManager`, `UserDefaults`, `Data(contentsOf`, `write(to`, `URLSession`, `Logger`, `os_log`, `print`, `NSLog`, `dump`, `debugPrint`. A test (`PrivacySourceScanTests`) reads the `.swift` files of the target (located through `#filePath`) and fails if any of these tokens appears outside comments. This is a guard, not a proof, and the tests say so. App wiring MUST NOT route cells to `AppLog`, `appendDebugLog`, `NavigationRecorder` or analytics SDKs; task 5.5 greps for it. The only persisted thing is the opt-in Boolean (D9).

### D9 Opt-in and flag

Two independent gates, both must be true: build or profile flag `IndooroPathAnalytics` in `Info.plist` (default `NO`; read through `AppEnvironment`, additionally requiring `allowsExtendedFeatures`), and the person's switch in settings, `@AppStorage("IndooroPathAnalyticsOptIn")`, default `false`, with a short German text that says: only anonymous walked cells of a store are sent after a visit, nothing identifies the phone, nothing is stored on the phone, switch off any time (wording is a team task under TD-14, the text in the task is a placeholder the team replaces). Switching off calls `setOptIn(false)` and cancels a pending delayed send. The collector never auto-enables, and the first-start introduction does not pre-select it. No other screen may turn the option on.

### D10 Layout and grid changes

The grid is bound when the layout of the active store is loaded (`PathGrid(width:height:)` from `layout.gridSize`). A layout refresh with a different grid size calls `bind` again, which discards the set (cells of the old grid could be out of range of the new one and the server would answer 400). The server validates against the current layout at request time, so a walk that ends after the store changed its layout may still be rejected; that is lost data, not an error to handle.

## Error cases

- No store or no grid bound, opt-in off, untrusted tick: `observe` returns nil, nothing is stored.
- Point not finite or outside the grid: ignored.
- Fewer than 3 distinct cells or shorter than 60 s: discarded at `finish`.
- Server answers 400, 404, 413, 429, 5xx, or the network fails: ignored, no retry, nothing stored.
- Opt-out while a send is pending: the delayed task is cancelled, the payload is dropped.

## Risks

- A walk is a set of cells; for a person with a very individual route in a quiet store the set may be recognisable by someone who knows the route. EP-46 handles this with k-anonymity on read; the client cannot do more without an identifier. Open question 2.
- Timing and address: the server sees one request per walk from one address shortly after the visit. Random delay reduces, not removes, the link. Open question 3.
- The estimated position can be wrong (`wasHeld`, outliers), so cells may be wrong or on the wrong side of a shelf. The upload is a statistic of the app's belief, not ground truth. Only trusted ticks are used; the quality of that gate is unmeasured here.
- Constants (`300`, `60`, `120`, `4 h`) are provisional and unmeasured.
- Feature does nothing until EP-46 is deployed; with the flag off the code path is not reachable.

## Migration

Additive: a new package target and one new endpoint file. Existing targets keep their API. `BeaconManager` gets one injected optional collector; with the flag off it is nil. Rollback: remove the target, the call and the settings row; the setting key is ignored.

## Open questions for the team (TD-14 covers the principle; these refine it)

1. Is opt-in in settings enough, or is a first-use notice or a store-entry prompt required (TD-14)?
2. Minimum walk length (3 cells, 60 s) and maximum 2000 cells: acceptable, or stricter (for example at least 10 cells)?
3. Random send delay (0 to 120 s) or longer, for example next foreground? Is the residual address exposure acceptable?
4. Which events end a walk (D4), in particular leaving the store area versus leaving the app.
5. Wording of the settings text and of the data description (team task).
