import Foundation
import Combine
import CoreGraphics
#if canImport(simd)
import simd
#endif
import IndooroNavigation
import IndooroPositioning

/// Vorschlag „Bist du bei <title>?“ fuer den aktiven Stopp (Ankunftserkennung, siehe ArrivalSuggestionDetector).
struct ArrivalSuggestion: Equatable {
    let stopID: String
    let title: String
}

/// Einziger Besitzer von Plan, aktivem Stopp, aktiver Route und Fortschritt (design.md D1).
/// Die Logik liegt in `NavigationSessionCore` (testbar im Package); diese Huelle veroeffentlicht den
/// Zustand fuer SwiftUI und abonniert `BeaconManager` (projizierte Position, Konfidenz, Kalibrierung) mit genau
/// einem Satz Combine-Abonnements. Ziele und Layoutwechsel meldet `AppModel`.
@MainActor
final class NavigationSession: ObservableObject {
    nonisolated deinit {}

    @Published private(set) var mode: NavigationSessionMode = .idle
    @Published private(set) var plan: [NavigationStop] = []
    @Published private(set) var activeStopID: String?
    @Published private(set) var navigationRoute: NavigationRoute = .empty
    /// Nur der Rest der Route (vom Fortschrittspunkt bis zum Ziel); die Karte zeichnet diese Polylinie.
    @Published private(set) var remainingRoute: NavigationRoute = .empty
    @Published private(set) var routeProgress: Float = 0
    @Published private(set) var remainingRouteLength: Float = 0
    @Published private(set) var isLowConfidence = false
    @Published private(set) var statusMessage: String?
    /// Positionsqualitaet und Halo-Radius aus dem Core (use-aisle-confidence-in-navigation 2.3).
    /// Ohne Qualitaetseingang gilt `degraded`, solange die Konfidenz niedrig ist, und der Halo-Radius ist `nil`.
    /// (Lokal: macOS/Xcode) Nicht gebaut: in der Cloud nur der Kern auf Linux.
    @Published private(set) var positionQuality: PositionQualityState = .tracking
    @Published private(set) var haloRadiusMeters: Float?
    /// Kartenpunkt des aktiven Stopps (Zielmarker im Einzelziel-Modus).
    @Published private(set) var targetPosition: CGPoint?
    /// Herkunft des Routenursprungs (Position, Eingang oder erledigter Stopp).
    @Published private(set) var routeOriginKind: NavigationRouteOriginKind = .position
    /// Zaehler fuer Tests und Replay-Auswertung (Section 10.1/10.2).
    @Published private(set) var routeBuildCount = 0
    @Published private(set) var rerouteCount = 0
    @Published private(set) var stopChangeWithoutEventCount = 0
    @Published private(set) var manualPositionCount = 0
    /// Offener Ankunftsvorschlag (nur waehrend einer Tour am aktiven Stopp); nie automatisch erledigt.
    @Published private(set) var arrivalSuggestion: ArrivalSuggestion?
    /// Zaehler der Ankunftsvorschlaege fuer die Studie (Anzeige, „Ja, erledigt“, „Noch nicht“).
    @Published private(set) var arrivalSuggestionShownCount = 0
    @Published private(set) var arrivalSuggestionAcceptedCount = 0
    @Published private(set) var arrivalSuggestionRejectedCount = 0

    /// Arrival suggestions need a moving position; replaced in tests, which must not start the radio.
    var isArrivalPositioningEnabled: () -> Bool

    /// Ways between the stops after the active one, in tour order. Only for drawing; computed when the plan or the
    /// floor plan changes, never on a position update.
    @Published private(set) var laterLegs: [NavigationRoute] = []

    /// Name aus der alten Schnittstelle; Views binden weiter daran.
    var navigationStatusMessage: String? { statusMessage }

    var remainingRoutePolyline: [SIMD2<Float>] { core.remainingRoutePolyline }

    private var core = NavigationSessionCore()
    /// The session as it was before the last stop was left, so that „Rückgängig“ restores order and origin.
    private var beforeLastStop: NavigationSessionCore?
    /// Position set by the shopper that ended with the last stop.
    private var positionBeforeLastStop: ShopperPosition?
    private var arrivalDetector: ArrivalSuggestionDetector
    /// Zeitstempel des letzten Positionsticks (gleiche Uhr wie der Detektor), fuer „Noch nicht“.
    private var lastTickTimestamp: TimeInterval = 0
    private let beaconManager: BeaconManager
    private let storeContext: StoreContext
    private var laterLegsPlan: [NavigationStop] = []
    private var laterLegsRevision = 0
    private var cancellables = Set<AnyCancellable>()
    /// Snapshot-Modus (Schalter `AppEnvironment.isShadowPositioningEnabled`): Positionsticks kommen aus dem
    /// `PositionSnapshot`-Strom der Engine statt aus `BeaconManager.navigationSamples`.
    private var snapshotTask: Task<Void, Never>?
    private var usesSnapshotStream = false
    private var snapshotPosition: SIMD2<Float>?
    private var snapshotTrusted = false

    init(
        beaconManager: BeaconManager,
        storeContext: StoreContext,
        arrivalConfig: ArrivalSuggestionConfig = NavigationSession.arrivalSuggestionConfig()
    ) {
        self.beaconManager = beaconManager
        self.storeContext = storeContext
        isArrivalPositioningEnabled = { [weak beaconManager] in
            guard let mode = beaconManager?.trackingMode else { return false }
            return mode != .debugNoBeacons
        }
        arrivalDetector = ArrivalSuggestionDetector(config: arrivalConfig)
        core.layoutChanged(graph: storeContext.navigationGraph, entrance: storeContext.layout?.graph.entrance)
        subscribe()
    }

    /// Standardwerte der Ankunftserkennung, mit optionalem Feldtuning aus AppEnvironment (nur DEBUG).
    nonisolated static func arrivalSuggestionConfig(tuning: AppEnvironment.ArrivalSuggestionTuning = AppEnvironment.arrivalSuggestionTuning) -> ArrivalSuggestionConfig {
        let base = ArrivalSuggestionConfig.defaults()
        return ArrivalSuggestionConfig(
            radiusMeters: tuning.radiusMeters.map { Float($0) } ?? base.radiusMeters,
            dwellSeconds: tuning.dwellSeconds ?? base.dwellSeconds,
            suppressionSeconds: base.suppressionSeconds
        )
    }

    // MARK: - Verbindung zu BeaconManager (7.8)

    private func subscribe() {
        if let snapshots = beaconManager.positionSnapshots() {
            usesSnapshotStream = true
            snapshotTask = Task { [weak self] in
                var adapter = SnapshotTickAdapter()
                for await snapshot in snapshots {
                    self?.handle(snapshot: snapshot, adapter: &adapter)
                }
            }
        } else {
            // Both publishers send on the main actor. Without a queue in between, no old sample can arrive after a
            // reset (other store, end of the simulation).
            beaconManager.navigationSamples
                .sink { [weak self] sample in
                    MainActor.assumeIsolated { self?.handle(sample) }
                }
                .store(in: &cancellables)
        }

        beaconManager.manualCalibrations
            .sink { [weak self] event in
                MainActor.assumeIsolated { self?.manualCalibration(at: SIMD2<Float>(event.mapPoint)) }
            }
            .store(in: &cancellables)

    }

    // MARK: - Ereignisse (design.md D1)

    /// `left`: the stop finished before this plan, for a tour that goes on after an app start. Without a trusted
    /// position the route starts there instead of at the entrance.
    func startTour(plan: [NavigationStop], after left: NavigationStop? = nil) {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.startTour, plan: plan)
        #endif
        seedPosition()
        if let left, !plan.isEmpty {
            core.startTour(plan: [left] + plan)
            core.stopCompleted()
        } else {
            core.startTour(plan: plan)
        }
        publish()
    }

    /// „Rückgängig“: stop `id` is active again, the others keep the order they had before it was left. Without a
    /// trusted position the route starts where it started then.
    func stopReopened(id: String, stops: [NavigationStop]) {
        seedPosition()
        clearArrivalSuggestion()
        let before = beforeLastStop
        let setPosition = beaconManager.isPositionTrusted ? nil : positionBeforeLastStop
        positionBeforeLastStop = nil
        beforeLastStop = nil
        let order = (before?.plan ?? plan).map(\.id)
        let position = { (stop: NavigationStop) in stop.id == id ? -1 : order.firstIndex(of: stop.id) ?? order.count }
        let restored = stops.sorted { position($0) < position($1) }
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.replan, plan: restored)
        #endif
        if let before, !beaconManager.isPositionTrusted {
            core = before
            core.listChanged(plan: restored)
            if let setPosition { beaconManager.restoreManualPosition(setPosition) }
        } else if core.mode == .tour {
            core.replanRequested(plan: restored)
        } else {
            core.startTour(plan: restored)
        }
        publish()
    }

    func setSingleTarget(_ point: CGPoint) {
        setSingleTarget(SIMD2<Float>(Float(point.x), Float(point.y)))
    }

    func setSingleTarget(_ point: SIMD2<Float>) {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.setTarget, x: point.x, y: point.y)
        #endif
        seedPosition()
        core.setSingleTarget(point)
        publish()
    }

    func stopCompleted() {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.stopDone)
        #endif
        seedPosition()
        clearArrivalSuggestion()
        beforeLastStop = core
        positionBeforeLastStop = beaconManager.dropManualPosition()
        if positionBeforeLastStop != nil { snapshotPosition = nil }
        core.stopCompleted()
        publish()
    }

    func stopSkipped() {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.stopSkipped)
        #endif
        seedPosition()
        clearArrivalSuggestion()
        beforeLastStop = core
        positionBeforeLastStop = nil
        core.stopSkipped()
        publish()
    }

    /// „Ja, erledigt“: zaehlt als akzeptiert und gibt den bestaetigten Vorschlag zurueck. Erledigt wird
    /// der Stopp NICHT hier, sondern der Aufrufer fuehrt den bestehenden Pfad aus
    /// (`ShoppingSessionManager.markCurrentStopDone` -> `stopCompleted`). Ohne Vorschlag: nil.
    @discardableResult
    func acceptArrivalSuggestion() -> ArrivalSuggestion? {
        guard let suggestion = arrivalSuggestion else { return nil }
        arrivalDetector.accept()
        arrivalSuggestion = nil
        publish()
        return suggestion
    }

    /// „Noch nicht“: zaehlt als abgelehnt und unterdrueckt Vorschlaege fuer diesen Stopp (30 s).
    func rejectArrivalSuggestion() {
        guard arrivalSuggestion != nil else { return }
        arrivalDetector.reject(at: lastTickTimestamp)
        arrivalSuggestion = nil
        publish()
    }

    func listChanged(plan: [NavigationStop]) {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.listChanged, plan: plan)
        #endif
        seedPosition()
        core.listChanged(plan: plan)
        publish()
    }

    func routeModeToggled(plan: [NavigationStop]) {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.routeModeToggled, plan: plan)
        #endif
        seedPosition()
        core.routeModeToggled(plan: plan)
        publish()
    }

    func replanRequested(plan: [NavigationStop]) {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.replan, plan: plan)
        #endif
        seedPosition()
        core.replanRequested(plan: plan)
        publish()
    }

    /// Stand des DEBUG-Schalters „Gangvertrauen“ im Core; `nil` = noch nie gesetzt (Core hat die Standardkonfiguration).
    private var appliedAisleConfidence = false
    private var appliedLayoutRevision: Int?

    /// Schaltet Qualitaetsautomat und Gang-Lookup im Core passend zum Schalter um. Aus (Standard) ist der Core
    /// unveraendert; der Lookup wird je Layout-Revision neu gebaut (`SpatialAisles`).
    private func applyQualityConfigurationIfNeeded() {
        let enabled = AppEnvironment.isAisleConfidenceEnabled
        let revision = storeContext.layoutRevision
        guard enabled != appliedAisleConfidence || (enabled && revision != appliedLayoutRevision) else { return }
        appliedAisleConfidence = enabled
        appliedLayoutRevision = revision
        guard enabled else {
            core.configureQuality(StabilizedNavigationConfig.default.quality, aisleLookup: nil)
            return
        }
        var config = StabilizedNavigationConfig.default.quality
        config.aislePosteriorEnabled = true
        let floor = storeContext.floor
        let lookup = SpatialAisles(
            gridWidth: Int(floor.width),
            gridHeight: Int(floor.height),
            elements: floor.elements
        ).lookup
        core.configureQuality(config, aisleLookup: lookup)
    }

    /// Called by `AppModel` for every new floor plan. With `forgettingPosition` (other store, end of the simulation)
    /// position, progress and target mean nothing any more, so the core starts afresh; a running tour is planned again
    /// by `ShoppingSessionManager` right after this.
    func useActiveLayout(forgettingPosition: Bool) {
        beforeLastStop = nil
        if forgettingPosition {
            core = NavigationSessionCore()
            appliedAisleConfidence = false
            snapshotPosition = nil
            snapshotTrusted = false
            clearArrivalSuggestion()
        }
        layoutChanged()
    }

    func layoutChanged(plan: [NavigationStop]? = nil) {
        applyQualityConfigurationIfNeeded()
        seedPosition()
        core.layoutChanged(graph: storeContext.navigationGraph, entrance: storeContext.layout?.graph.entrance, plan: plan)
        publish()
    }

    func manualCalibration(at projected: SIMD2<Float>) {
        core.manualCalibration(at: projected)
        publish()
    }

    func stopTour() {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.stopTour)
        #endif
        clearArrivalSuggestion()
        beforeLastStop = nil
        core.stopTour()
        publish()
    }

    func clearTarget() {
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.clearTarget)
        #endif
        core.clearTarget()
        publish()
    }

    // MARK: - Intern

    /// Ein Positionstick. Intern (nicht privat), damit Tests Ticks einspielen koennen.
    func handle(_ sample: NavigationSample) {
        applyQualityConfigurationIfNeeded()
        if sample.quality != nil || sample.display != nil {
            // Nur mit DEBUG-Schalter „Gangvertrauen“: Qualitaetsautomat und Gang statt der zweistufigen Konfidenz.
            core.tickUpdated(
                projected: sample.projectedPosition,
                confidence: sample.confidence,
                at: sample.timestamp,
                trusted: sample.isTrusted,
                quality: sample.quality,
                display: sample.display
            )
        } else {
            core.tickUpdated(
                projected: sample.projectedPosition,
                confidence: sample.confidence,
                at: sample.timestamp,
                trusted: sample.isTrusted,
                positionUnknown: sample.isPositionUnknown
            )
        }
        lastTickTimestamp = sample.timestamp
        updateArrivalSuggestion(with: sample)
        publish()
    }

    /// Ein Snapshot der Engine: Ticks wie bisher, Kalibrierung nur als Merker (das Ereignis kommt von `BeaconManager`).
    private func handle(snapshot: PositionSnapshot, adapter: inout SnapshotTickAdapter) {
        switch adapter.consume(snapshot) {
        case .tick(let tick)?:
            if let point = tick.projectedPosition { snapshotPosition = point }
            snapshotTrusted = snapshot.isTrusted
            handle(NavigationSample(
                projectedPosition: tick.projectedPosition,
                confidence: tick.confidence,
                timestamp: tick.timestamp,
                isTrusted: tick.isTrusted
            ))
        case .calibrated(let point)?:
            snapshotPosition = point
            snapshotTrusted = true
        case nil:
            break
        }
    }

    /// Speist den Detektor mit dem aktiven Stopp der Tour (nach dem Tick, damit der Stopp aktuell ist).
    private func updateArrivalSuggestion(with sample: NavigationSample) {
        let tourStop = core.mode == .tour ? core.activeStop : nil
        let event = arrivalDetector.update(
            position: sample.projectedPosition,
            trusted: sample.isTrusted,
            positioningEnabled: isArrivalPositioningEnabled(),
            activeStopID: tourStop?.id,
            stopPoint: tourStop?.mapPoint,
            at: sample.timestamp
        )
        switch event {
        case .shown(let stopID)?:
            arrivalSuggestion = ArrivalSuggestion(stopID: stopID, title: tourStop?.title ?? "")
        case .withdrawn?:
            arrivalSuggestion = nil
        case nil:
            break
        }
    }

    /// Verwirft Vorschlag und Dwell-Lauf; Zaehler bleiben erhalten.
    private func clearArrivalSuggestion() {
        arrivalDetector.reset()
        arrivalSuggestion = nil
    }

    private func seedPosition() {
        if usesSnapshotStream {
            if let snapshotPosition { core.seedPosition(snapshotPosition, trusted: snapshotTrusted) }
            return
        }
        guard let position = beaconManager.userPosition else { return }
        core.seedPosition(
            SIMD2<Float>(Float(position.x), Float(position.y)),
            trusted: beaconManager.isPositionTrusted
        )
    }

    private func updateLaterLegs() {
        let stops = core.mode == .tour ? core.plan : []
        let revision = storeContext.layoutRevision
        guard stops != laterLegsPlan || revision != laterLegsRevision else { return }
        laterLegsPlan = stops
        laterLegsRevision = revision
        // A scratch core draws each leg with the same rules as the active route; `IndooroKit` exposes no other way.
        var planner = NavigationSessionCore()
        planner.layoutChanged(graph: storeContext.navigationGraph)
        assign(\.laterLegs, zip(stops, stops.dropFirst()).compactMap { from, to in
            planner.stopTour()
            planner.manualCalibration(at: from.routeEndpoint)
            planner.setSingleTarget(to.routeEndpoint)
            return planner.activeRoute.map { NavigationRoute(points: $0.points) }
        })
    }

    var studyCounters: StudyCounters {
        StudyCounters(
            routeBuildCount: routeBuildCount,
            rerouteCount: rerouteCount,
            stopChangeWithoutEventCount: stopChangeWithoutEventCount,
            manualPositionCount: manualPositionCount,
            arrivalSuggestionShownCount: arrivalSuggestionShownCount,
            arrivalSuggestionAcceptedCount: arrivalSuggestionAcceptedCount,
            arrivalSuggestionRejectedCount: arrivalSuggestionRejectedCount
        )
    }

    private func publish() {
        updateLaterLegs()
        assign(\.mode, core.mode)
        assign(\.plan, core.plan)
        assign(\.activeStopID, core.activeStopID)
        assign(\.isLowConfidence, core.isLowConfidence)
        assign(\.statusMessage, core.statusMessage)
        assign(\.positionQuality, core.positionQuality)
        assign(\.haloRadiusMeters, core.haloRadiusMeters)
        assign(\.routeProgress, core.routeProgress)
        assign(\.remainingRouteLength, core.remainingRouteLength)

        let route = core.activeRoute.map { NavigationRoute(points: $0.points) } ?? .empty
        assign(\.navigationRoute, route)
        assign(\.remainingRoute, NavigationRoute(points: core.remainingRoutePolyline))

        let target = core.activeStop.map { CGPoint(x: CGFloat($0.mapPoint.x), y: CGFloat($0.mapPoint.y)) }
        assign(\.targetPosition, target)

        assign(\.routeOriginKind, core.routeOriginKind)
        assign(\.routeBuildCount, core.routeBuildCount)
        assign(\.rerouteCount, core.rerouteCount)
        assign(\.stopChangeWithoutEventCount, core.stopChangeWithoutEventCount)
        assign(\.manualPositionCount, core.manualPositionCount)

        // Ein Vorschlag gilt nur, solange genau dieser Stopp in einer Tour aktiv ist.
        if let suggestion = arrivalSuggestion, core.mode != .tour || suggestion.stopID != core.activeStopID {
            arrivalSuggestion = nil
        }
        assign(\.arrivalSuggestionShownCount, arrivalDetector.counters.shown)
        assign(\.arrivalSuggestionAcceptedCount, arrivalDetector.counters.accepted)
        assign(\.arrivalSuggestionRejectedCount, arrivalDetector.counters.rejected)
    }

    private func assign<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<NavigationSession, Value>, _ value: Value) {
        if self[keyPath: keyPath] != value {
            self[keyPath: keyPath] = value
        }
    }
}
