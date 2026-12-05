## Context

Real code (verified):

- `BeaconManager.handleDetectedStoreBeacon(_:rssi:)`: drops `rssi < -95`, skips a key that is pending or already `activeStoreBeaconIdentityKey`, skips a failed key for 15 s, then `performRequest` on `storeLookupURL`; HTTP 404 clears the detected store, success calls `applyDetectedStore`.
- `applyDetectedStore`: sets `detectedStore` and `activeStoreBeaconIdentityKey` and calls `loadStoreLayout(for:identityKey:source: .beacon)` unless that store's layout is already active in `currentServer` mode. In the pilot build (`!AppEnvironment.allowsExtendedFeatures`) it only sets `suggestedPilotStore`.
- `loadStoreLayout(storeId:)` (picker) uses source `.manual`; nothing remembers that the shopper chose by hand.
- `StoreDetectionService` (actor, `IndooroPositioning`, Apple only, behind a flag, not used by the app) has the same lookup rules and no entry decision.
- `IndooroNavigation` is the portable target (Foundation + `IndooroModels`); `BeaconSample` and `BeaconIdentity` live in the Apple-only `IndooroPositioning`, so the core cannot use them.

## Goals / Non-Goals

Goals: a store is activated by beacon only after consistent evidence; a manual choice is never overridden silently; leaving is a first-class event; the rule is pure and tested on Linux.

Non-Goals: background or region-based detection, notifications, geofencing, any new permission; changing lookup rules, API or backend; indoor position; thresholds claimed as measured.

## Decisions

### D1 Pure tracker in `IndooroNavigation/StoreEntry/`

Alternatives: (a) new SwiftPM target `IndooroStoreEntry` (needs `Package.swift` edit, shared with EP-01 and EP-05, for 150 lines); (b) inside `IndooroPositioning` next to `StoreDetectionService` (Apple only, no Linux tests, violates AD-7 spirit). Chosen: existing portable target, own subfolder, no manifest change.

### D2 Data shapes

```swift
public struct StoreEntryConfig: Equatable, Sendable {
    public var confirmCount = 3            // readings of one store inside confirmWindowSeconds
    public var confirmWindowSeconds = 10.0
    public var enterRSSI = -85             // dBm, mean of the strongest readings
    public var rivalMarginDb = 6           // another store this close blocks a decision
    public var leaveAfterSilenceSeconds = 120.0
    public var switchSilenceSeconds = 30.0
}
public struct StoreEntryObservation: Equatable, Sendable {
    public let storeId: UUID; public let beaconKey: String   // opaque, e.g. uuidLookupKey
    public let rssi: Int; public let timestamp: TimeInterval
}
public enum StoreEntryDecision: Equatable, Sendable {
    case none, entered(UUID), switched(from: UUID, to: UUID), left(UUID), suggested(UUID)
}
public struct StoreEntryTracker {
    public init(config: StoreEntryConfig = .init())
    public mutating func observe(_ o: StoreEntryObservation) -> StoreEntryDecision
    public mutating func tick(now: TimeInterval) -> StoreEntryDecision   // leave by silence
    public mutating func pin(_ storeId: UUID?)                          // manual choice, nil unpins
    public mutating func reset()
    public private(set) var currentStoreId: UUID?
}
```

All values are provisional, labelled "not measured" in code comments and in the docs. Time is passed in (`TestClock` style), so there is no timer and no wall clock.

### D3 Evidence and decisions

Per store a list of readings inside the last `confirmWindowSeconds` (older ones dropped on every call; rssi >= 0 and non-finite timestamps ignored; a timestamp older than the newest seen is clamped to it). Store score = mean of the three strongest readings. A store is confirmed when it has at least `confirmCount` readings and score >= `enterRSSI`. Rival rule: if another store has a score within `rivalMarginDb` of the candidate (or higher), no decision (`none`) until one leads by the margin; ambiguity never picks a store (matches "do not switch to a guessed store").

- No current store and a confirmed candidate: `entered`.
- Current store C, confirmed candidate D != C: `switched` only if C was last heard at least `switchSilenceSeconds` ago, or D's score exceeds C's score by `rivalMarginDb`. Otherwise `none`.
- Readings of C refresh `lastHeard(C)`; `tick(now:)` returns `left(C)` once `now - lastHeard(C) >= leaveAfterSilenceSeconds` and clears `currentStoreId`.
- Pinned store P (manual): `currentStoreId` is P; a confirmed different candidate yields `suggested(D)` once per candidate until the pin changes; `switched` and `left` are never produced while pinned. Unpin keeps P as current.

Alternatives: single reading plus dwell time (rejected: BLE readings are sparse, count is simpler to test); a hidden Markov or Bayes model (rejected: no data to fit, AD-2 spirit); GPS geofence (rejected: new permission use, indoor inaccuracy).

### D4 App wiring

The lookup keeps its job (resolve beacon to store, 404 handling, cooldown). A new in-memory dictionary beacon key to store id is filled from lookup results (never persisted, cleared on app start). Every ranged or advertised beacon with a known mapping is fed to the tracker (including repeats, which is what builds the count). `applyDetectedStore` no longer loads a layout by itself; it registers the mapping and feeds the observation. The layout is loaded on `entered` and `switched` with source `.beacon`; `suggested` sets a published `suggestedStoreSwitch` (store summary) that the UI may show; `left` clears `detectedStore` only (the layout stays usable). `loadStoreLayout(storeId:)` calls `pin(storeId)`; the "Aktuelles Server-Layout" selection calls `pin(nil)`. The pilot-build branch (`suggestedPilotStore`) is kept and fed from `entered` too.

### D5 Privacy

Readings and the mapping live only in memory; nothing is logged beyond the existing debug log lines (which already contain the beacon key; no store id is added to remote logs); no new request, no persistence, no analytics. The decision core has no I/O at all. No `Info.plist` or capability change.

## Data and error cases

Empty or one-sided data: no store known gives `none`. Same beacon key mapped to two stores (backend inconsistency): the later lookup result replaces the earlier one. Clock jump backwards: clamped. Clock jump forwards over `leaveAfterSilenceSeconds`: next `tick` gives one `left`. Layout load fails after `entered`: the existing failure rules stay (store context visible, 15 s cooldown); the tracker is not told, `currentStoreId` stays, so no loop.

## Risks

- Confirmation delays store switching by up to the window; mitigated by small defaults and by manual picker always available.
- Defaults unmeasured: wrong values could delay or suppress detection; they are constants in one struct and in tests; tuning task is tagged `(Gerät: ...)`.
- `BeaconManager.swift` conflicts with EP-04, EP-05, EP-07; the wiring is a small, separate group.

## Migration

None. Behaviour change: store activation by beacon happens about 1 to 10 s later and never over a manual choice. The spec requirement is MODIFIED accordingly.

## Open questions for the team

1. TD-16: background entry detection (region monitoring, `Always` permission, background mode, privacy notice) wanted at all?
2. Should `suggested` show a banner ("Du scheinst in <Markt> zu sein") or stay silent in the picker only?
3. Are placeholders for the thresholds acceptable until a field walk exists, or must the feature stay behind a flag?
4. Leave: should `left` also hide the store name in the header, or keep it until the shopper closes the app?
