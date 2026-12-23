import IndooroModels
import Foundation
import CoreBluetooth
import Combine
import CoreGraphics
import CoreLocation
import CoreMotion
#if canImport(simd)
import simd
#endif
import IndooroNetworking
import IndooroNavigation
import IndooroPositioning
import IndooroPersistence

/// Ein Tick der Ortung fuer die Navigations-Session: projizierte Position (falls es eine
/// Loesung gab) und Konfidenz. Kommt ueber ein Subject, damit Views nicht pro Tick neu rendern.
struct NavigationSample {
    let projectedPosition: SIMD2<Float>?
    let confidence: Float
    let timestamp: TimeInterval
    /// Position ist vertraut: Beacon-Tracking aktiv, Solver-Loesung vorhanden, Konfidenz nicht niedrig.
    let isTrusted: Bool
    /// Zustand `PositionDisplay.unknown`: keine Loesung laenger als die Haltezeit (Banner „Position unbekannt“).
    var isPositionUnknown = false
    /// Nur gesetzt, wenn der DEBUG-Schalter „Gangvertrauen“ an ist (sonst `nil`: alter Pfad, unveraendertes Verhalten).
    var quality: NavigationEstimateQuality?
    var display: PositionDisplay?
}

struct ManualCalibrationEvent: Equatable {
    let revision: Int
    let mapPoint: CGPoint
    let timestamp: TimeInterval
}

struct NavigationRoute: Equatable {
    let points: [SIMD2<Float>]
    let signature: String

    static let empty = NavigationRoute(points: [])

    var pointCount: Int { points.count }
    var cgPoints: [CGPoint] { points.map(CGPoint.init) }

    init(points: [SIMD2<Float>]) {
        self.points = NavigationRoute.removeConsecutiveDuplicates(points)
        self.signature = NavigationRoute.computeSignature(for: self.points)
    }

    private static func removeConsecutiveDuplicates(_ points: [SIMD2<Float>]) -> [SIMD2<Float>] {
        guard let first = points.first else { return [] }
        var cleaned: [SIMD2<Float>] = [first]
        cleaned.reserveCapacity(points.count)
        for point in points.dropFirst() where cleaned.last != point {
            cleaned.append(point)
        }
        return cleaned
    }

    private static func computeSignature(for points: [SIMD2<Float>]) -> String {
        var hash: UInt64 = 1469598103934665603
        let prime: UInt64 = 1099511628211

        func mix(_ value: Int64) {
            var raw = UInt64(bitPattern: value)
            for _ in 0..<8 {
                hash ^= (raw & 0xFF)
                hash &*= prime
                raw >>= 8
            }
        }

        for point in points {
            let quantizedX = Int64((point.x * 1000).rounded())
            let quantizedY = Int64((point.y * 1000).rounded())
            mix(quantizedX)
            mix(quantizedY)
        }

        return String(hash, radix: 16, uppercase: false)
    }
}

enum TrackingMode: String, CaseIterable, Identifiable {
    case beacon
    case debugNoBeacons
    #if DEBUG
    /// The position comes from `SimulatedWalk`; radio and compass are off.
    case simulated
    #endif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beacon:
            return "Mit Ortung"
        case .debugNoBeacons:
            return "Ohne Ortung"
        #if DEBUG
        case .simulated:
            return String(localized: "Simulation")
        #endif
        }
    }
}

final class BeaconManager: NSObject, ObservableObject, CBCentralManagerDelegate, CLLocationManagerDelegate {
    // MARK: - Public state

    @Published var beacons: [IndooroBeacon] = []

    /// The one position of the shopper, with its source and trust; `nil` = unknown.
    @Published private(set) var position: ShopperPosition?
    var userPosition: CGPoint? { position?.point }
    var isPositionTrusted: Bool { position?.isTrusted ?? false }
    @Published var userHeadingRadians: Float?
    @Published var isUserHeadingReliable = false

    @Published var navigationStatusMessage: String?
    @Published var manualCalibrationEvent: ManualCalibrationEvent?


    @Published var tapSetsTarget = false
    @Published private(set) var trackingMode: TrackingMode = .debugNoBeacons
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var locationAuthorization: CLAuthorizationStatus = .notDetermined
    /// Store of a received beacon that the shopper may open (profile `pilot`); never opened on its own.
    @Published private(set) var suggestedStore: MobileStoreSummary?
    #if DEBUG
    /// In-App-Protokoll der letzten Ortungs- und Netzwerkereignisse; nur in DEBUG-Builds, sichtbar in den Einstellungen unter „Diagnose“.
    @Published private(set) var debugLogLines: [String] = []
    #endif

    // MARK: - Config

    private let storeContext: StoreContext
    private let storeDetection: any StoreDetectionBackend
    private var layoutSubscription: AnyCancellable?
    private var selectionLogSubscription: AnyCancellable?
    private let preferIBeaconRanging = true
    private let minimumStoreLookupRSSI = -95
    private let storeLookupFailureCooldown: TimeInterval = 15
    #if DEBUG
    private let debugLogLimit = 80
    #endif
    private let storeDetectionRefreshInterval: TimeInterval = 60

    // MARK: - Bluetooth internals

    private var centralManager: CBCentralManager?
    private var isScanningBeacons = false
    nonisolated(unsafe) private var updateTimer: Timer?
    private let startTime = Date()
    /// Neue Ortungs-Engine im Schattenbetrieb; `nil`, solange der Schalter aus ist (Standard).
    private var shadowPositioning: ShadowPositioning?

    /// Strom der Engine-Snapshots fuer `NavigationSession`; `nil`, solange der Schalter aus ist.
    func positionSnapshots() -> AsyncStream<PositionSnapshot>? {
        shadowPositioning?.snapshots()
    }
    nonisolated(unsafe) private let locationManager = CLLocationManager()
    private var rangingConstraints: [CLBeaconIdentityConstraint] = []
    private var activeRangingConstraints: [CLBeaconIdentityConstraint] = []
    private var isRangingIBeacons = false
    private var lastIBeaconRangingUpdateAt: TimeInterval?
    private var pendingStoreLookupIdentityKey: String?
    private var activeStoreBeaconIdentityKey: String?
    private var lastFailedStoreLookupIdentityKey: String?
    private var lastFailedStoreLookupAt: TimeInterval?
    private var storeDetectionIBeaconUUIDs: Set<UUID> = []
    private var isLoadingStoreDetectionBeacons = false
    private var lastStoreDetectionBeaconRefreshAt: TimeInterval?
    #if DEBUG
    private var lastDebugLogAtByKey: [String: TimeInterval] = [:]

    private static let debugTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_AT")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()
    #endif

    // MARK: - Stabilized navigation pipeline

    private let navigationConfig = StabilizedNavigationConfig.default

    /// Ausgang zur Navigations-Session (Abonnement in `NavigationSession`).
    let navigationSamples = PassthroughSubject<NavigationSample, Never>()
    let manualCalibrations = PassthroughSubject<ManualCalibrationEvent, Never>()
    /// Positionsschaetzer hinter `PositionEstimating` (Standard `trilateration`: Messspeicher, Solver, Schaetzer,
    /// Projektion), gemeinsam mit `NavigationReplay`. Wird einmal gebaut und bei Layoutwechsel nur `reconfigure`d,
    /// so bleibt der Messspeicher darin erhalten.
    private var positioningStrategy: (any PositionEstimating)?

    private var lastRawPosePoint: SIMD2<Float>?
    private var lastRawPoseTimestamp: TimeInterval?
    private var lastHeadingRadians: Float?
    private var lastHeadingTimestamp: TimeInterval?

    nonisolated(unsafe) private let motionManager = CMMotionManager()
    private var rawDeviceHeadingRadians: Float?
    private var smoothedDisplayHeadingRadians: Float?
    private let headingDisplaySmoothingAlpha: Float = 0.24
    private let headingReliabilityTimeout: TimeInterval = 1.4

    private var manualCalibrationRevision: Int = 0
    private var storeOfPosition: UUID?
    /// Manuelle Kalibrierung gilt als vertraut, bis ein sicherer Solver-Tick eintrifft.
    private var manualPositionHolds = false
    /// Nicht zugeordnete iBeacon-Identitaeten (Anzahl Sichtungen) fuer das Debug-Log; wird mit dem Layout geleert.
    private var unmatchedBeaconCounts: [BeaconIdentity: Int] = [:]
    /// Nach Wechsel zu `.beacon` endet die manuelle Haltung erst mit dem naechsten Tick.
    private var resetManualHoldOnNextTick = false
    private var isUpdatingHeading = false
    private var latestHeadingAccuracyDegrees: CLLocationDirection = -1
    private let reliableHeadingAccuracyThreshold: CLLocationDirection = 25
    private let calibrationPromptHeadingAccuracyThreshold: CLLocationDirection = 20

    var debugLogText: String {
        #if DEBUG
        debugLogLines.joined(separator: "\n")
        #else
        ""
        #endif
    }

    // MARK: - Lifecycle

    #if DEBUG
    /// Startargument `-uiTesting` (nur DEBUG): Modus „Ohne Ortung“, keine Standort-Abfrage.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    #endif

    init(storeContext: StoreContext, dependencies: AppDependencies) {
        self.storeContext = storeContext
        storeDetection = APIStoreDetectionBackend(client: dependencies.apiClient)
        super.init()
        appendDebugLog("BeaconManager init")
        #if DEBUG
        if Self.isUITesting {
            // UI-Tests (add-ios-pilot-ui-tests): ohne Ortung starten, keine Berechtigungsdialoge.
            trackingMode = .debugNoBeacons
        }
        NavigationRecorder.shared.layoutProvider = { [weak self] in self?.currentLayoutRecord }
        NavigationRecorder.shared.isSimulating = { [weak self] in self?.trackingMode == .simulated }
        #endif
        if AppEnvironment.isShadowPositioningEnabled {
            shadowPositioning = ShadowPositioning(dependencies: dependencies, legacyPosition: { [weak self] in self?.userPosition })
        }
        // `@Published` sends before the property changes, so `use` works on the passed value only.
        layoutSubscription = storeContext.$layout.compactMap(\.self).sink { [weak self] in self?.use($0) }
        selectionLogSubscription = storeContext.$selection.sink { [weak self] in
            self?.appendDebugLog("Filialauswahl: \(String(describing: $0).prefix(200))")
        }
        startMotionUpdates()

        locationManager.delegate = self
        locationManager.pausesLocationUpdatesAutomatically = true
        locationAuthorization = locationManager.authorizationStatus
        startUpdateTimer()
        refreshStoreDetectionBeaconsIfNeeded(force: true)
    }

    nonisolated deinit {
        updateTimer?.invalidate()
        motionManager.stopDeviceMotionUpdates()
        locationManager.stopUpdatingHeading()
    }

    #if DEBUG
    /// Identitaet des aktiven Layouts fuer die erste Zeile einer Aufzeichnung.
    fileprivate var currentLayoutRecord: LayoutRecord {
        LayoutRecord(
            t: Date().timeIntervalSince1970,
            layoutId: nil,
            revision: storeContext.layoutRevision,
            shopName: storeContext.activeStore?.name ?? storeContext.layout?.data.shopName
        )
    }
    #endif

    // MARK: - Public controls

    func clearDebugLog() {
        #if DEBUG
        debugLogLines.removeAll()
        lastDebugLogAtByKey.removeAll()
        appendDebugLog("Debug-Protokoll geleert")
        #endif
    }

    func setTrackingMode(_ mode: TrackingMode) {
        guard trackingMode != mode else {
            return
        }
        #if DEBUG
        if mode == .simulated {
            guard canSimulate else { return }
        } else if trackingMode == .simulated {
            setPosition(nil)
        }
        #endif

        trackingMode = mode

        switch mode {
        case .beacon:
            shadowPositioning?.start()
            resetManualHoldOnNextTick = true
            if centralManager == nil { centralManager = CBCentralManager(delegate: self, queue: nil) }
            requestLocationAuthorizationIfNeeded()
            configureBeaconScanningForCurrentMode()

        case .debugNoBeacons:
            turnRadioOff()
        #if DEBUG
        case .simulated:
            turnRadioOff()
            stopHeadingUpdates()
            publishUserHeading(nil)
            isUserHeadingReliable = false
        #endif
        }
    }

    private func turnRadioOff() {
        shadowPositioning?.stop()
        stopIBeaconRanging()
        stopBeaconScan()
        clearBeaconMeasurements()
        tapSetsTarget = false
        // Ohne Beacons gibt es keine Solver-Position; nur eine manuelle Position bleibt vertraut.
        if !manualPositionHolds { distrustPosition() }
        navigationSamples.send(
            NavigationSample(
                projectedPosition: nil,
                confidence: 1,
                timestamp: Date().timeIntervalSince1970,
                isTrusted: false
            )
        )
        navigationStatusMessage = nil
    }

    #if DEBUG
    /// A recording must never contain simulated positions, and the shadow estimator would replace them in the route.
    var canSimulate: Bool {
        !NavigationRecorder.shared.isActive && !AppEnvironment.isShadowPositioningEnabled
    }

    /// Only for `SimulatedWalk`; ignored in every other mode.
    func publishSimulatedPosition(_ point: CGPoint, at timestamp: TimeInterval) {
        guard trackingMode == .simulated else { return }
        manualPositionHolds = false
        setPosition(ShopperPosition(point: point, source: .simulated, isTrusted: true))
        navigationSamples.send(
            NavigationSample(projectedPosition: SIMD2<Float>(point), confidence: 1, timestamp: timestamp, isTrusted: true)
        )
    }
    #endif

    /// Position set by the shopper: `.manual` for a tap on the map, `.anchor` for a scanned QR code.
    /// It counts as trusted until a trusted beacon tick arrives or another store is opened.
    func setManualUserPosition(_ point: CGPoint, source: PositionSource = .manual) {
        runManualCalibration(SIMD2<Float>(Float(point.x), Float(point.y)), source: source)
    }

    /// The shopper finished a stop: a position they set before is where they were, not where they are.
    /// Returns it, so that „Rückgängig“ can bring it back.
    func dropManualPosition() -> ShopperPosition? {
        guard manualPositionHolds, let set = position else { return nil }
        manualPositionHolds = false
        setPosition(nil)
        return set
    }

    func restoreManualPosition(_ set: ShopperPosition) {
        manualPositionHolds = true
        setPosition(set)
    }

    func calibrateAtCurrentEstimate() {
        guard let userPosition else { return }
        setManualUserPosition(userPosition)
    }

    // MARK: - BLE update loop

    private func startUpdateTimer() {
        updateTimer?.invalidate()
        updateTimer = Timer.scheduledTimer(
            withTimeInterval: navigationConfig.beacon.updateIntervalSeconds,
            repeats: true
        ) { [weak self] _ in
            self?.processBufferAndCalculate()
        }
    }

    private func processBufferAndCalculate() {
        guard trackingMode == .beacon else {
            return
        }

        let timestamp = Date().timeIntervalSince1970
        if Date().timeIntervalSince(startTime) < navigationConfig.beacon.warmupSeconds {
            return
        }

        if preferIBeaconRanging && isRangingIBeacons {
            startBeaconScan()
        }
        refreshStoreDetectionBeaconsIfNeeded()

        applyPositioningStrategyChoiceIfNeeded()
        guard let positioningStrategy else {
            return
        }

        let estimate = positioningStrategy.estimate(at: timestamp)
        refreshBeaconUI(at: timestamp)
        publish(estimate)
    }

    /// Spiegelt die je Tick gewaehlte Quelle (Ranging vor RSSI) in die Beacon-Anzeige.
    /// Das Array wird einmal je Tick als Ganzes zugewiesen und nur, wenn sich die Anzeige aendert.
    private func refreshBeaconUI(at timestamp: TimeInterval) {
        var updatedBeacons = beacons
        var didChange = false
        let readings = positioningStrategy?.beaconReadings(at: timestamp) ?? [:]

        for index in updatedBeacons.indices {
            let beacon = updatedBeacons[index]
            var updated = beacon
            if let reading = readings[beacon.name] {
                updated.rssi = reading.rssi
                updated.distance = reading.distanceMeters
                updated.lastSeenAt = reading.lastSeenAt
                updated.measurementQuality = Double(reading.quality)
                updated.txPower = reading.txPower.map(Double.init)
            } else {
                updated.rssi = 0
                updated.distance = 0
                updated.lastSeenAt = nil
                updated.measurementQuality = 0
                updated.txPower = nil
            }

            if updated.rssi != beacon.rssi
                || updated.distance != beacon.distance
                || updated.lastSeenAt != beacon.lastSeenAt
                || updated.measurementQuality != beacon.measurementQuality
                || updated.txPower != beacon.txPower {
                updatedBeacons[index] = updated
                didChange = true
            }
        }

        if didChange {
            beacons = updatedBeacons
        }
    }

    /// Veroeffentlicht das Ergebnis eines Ticks: Rohposition und Blickrichtung aus dem geloesten Punkt,
    /// projizierte Position bei jedem Tick (die Glaettung fuer die Darstellung uebernimmt die Marker-Animation).
    /// Nur im Modus „Mit Ortung“ gerufen. Nicht privat: Tests speisen Ticks ohne Funk ein.
    func publish(_ estimate: PositionEstimate) {
        // `lastKnown` und `unknown` sind nie vertraut (kein Punkt in diesen Ticks).
        let isTrusted = estimate.point != nil
            && estimate.confidence >= navigationConfig.confidence.lowThreshold
        // Strategien ohne Anzeigemodell (`display == nil`): ohne Punkt gilt die Position als unbekannt.
        let isUnknown: Bool
        if let display = estimate.display {
            isUnknown = display == .unknown
        } else {
            isUnknown = estimate.point == nil
        }

        if resetManualHoldOnNextTick {
            resetManualHoldOnNextTick = false
            manualPositionHolds = false
        }
        if isTrusted {
            manualPositionHolds = false
        }

        if let solvedPoint = estimate.rawPoint {
            let movementHeading = estimateHeading(currentPoint: solvedPoint, timestamp: estimate.t)
            let reliableHeading = movementHeading ?? recentReliableMovementHeading(at: estimate.t)
            updateDisplayedUserHeading(
                movementHeading: reliableHeading,
                movementHeadingIsFresh: movementHeading != nil
            )
        }

        if manualPositionHolds {
            // The point the shopper set stays until a trusted tick replaces it (same rule as the route origin).
        } else if let point = estimate.point {
            setPosition(ShopperPosition(point: CGPoint(point), source: .beacon, isTrusted: isTrusted))
        } else if isUnknown {
            setPosition(nil)
        } else {
            distrustPosition()
        }

        // Qualitaetseingang nur mit DEBUG-Schalter; ohne Schalter bleibt der Tick wie bisher.
        let qualityInput: (quality: NavigationEstimateQuality?, display: PositionDisplay?)? =
            AppEnvironment.isAisleConfidenceEnabled
            ? (NavigationEstimateQuality.make(from: estimate, config: navigationConfig.quality), estimate.display)
            : nil
        navigationSamples.send(
            NavigationSample(
                projectedPosition: estimate.point,
                confidence: estimate.confidence,
                timestamp: estimate.t,
                isTrusted: isTrusted,
                isPositionUnknown: isUnknown && !manualPositionHolds,
                quality: qualityInput?.quality,
                display: qualityInput?.display
            )
        )
    }

    /// Publishes only changes, so that unchanged ticks do not redraw any view.
    private func setPosition(_ new: ShopperPosition?) {
        if position != new { position = new }
    }

    /// The point stays visible but no longer starts a route.
    private func distrustPosition() {
        setPosition(position.map { ShopperPosition(point: $0.point, source: $0.source, isTrusted: false) })
    }

    // MARK: - Manual calibration

    private func runManualCalibration(_ mapPoint: SIMD2<Float>, source: PositionSource) {
        let timestamp = Date().timeIntervalSince1970
        #if DEBUG
        NavigationRecorder.shared.recordEvent(.calibrate, x: mapPoint.x, y: mapPoint.y)
        #endif

        // Projizieren, Schaetzer auf den projizierten Punkt setzen (verwirft Sprung-Kandidaten).
        let effectivePoint = positioningStrategy?.calibrate(to: mapPoint, at: timestamp) ?? mapPoint
        lastRawPosePoint = effectivePoint
        lastRawPoseTimestamp = timestamp
        lastHeadingRadians = nil
        lastHeadingTimestamp = nil
        smoothedDisplayHeadingRadians = nil

        shadowPositioning?.calibrate(to: effectivePoint)
        manualCalibrationRevision += 1
        let event = ManualCalibrationEvent(
            revision: manualCalibrationRevision,
            mapPoint: CGPoint(effectivePoint),
            timestamp: timestamp
        )

        // Manuelle Position gilt als vertraut, bis ein sicherer Solver-Tick eintrifft.
        manualPositionHolds = true
        setPosition(ShopperPosition(point: event.mapPoint, source: source, isTrusted: true))

        // Die Session baut nur die Route zum aktiven Stopp von hier neu (Plan bleibt).
        manualCalibrations.send(event)

        publishUserHeading(nil)
        isUserHeadingReliable = false
        manualCalibrationEvent = event
    }

    // MARK: - Confidence + heading

    private func estimateHeading(currentPoint: SIMD2<Float>, timestamp: TimeInterval) -> Float? {
        defer {
            lastRawPosePoint = currentPoint
            lastRawPoseTimestamp = timestamp
        }

        guard let previousPoint = lastRawPosePoint,
              let previousTimestamp = lastRawPoseTimestamp else {
            return nil
        }

        let dt = timestamp - previousTimestamp
        guard dt > 0 else {
            return nil
        }

        let delta = currentPoint - previousPoint
        let movement = simd_length(delta)
        guard movement > 0.12 else {
            return nil
        }

        lastHeadingRadians = atan2(delta.x, delta.y)
        lastHeadingTimestamp = timestamp
        return lastHeadingRadians
    }

    private func startMotionUpdates() {
        guard motionManager.isDeviceMotionAvailable else {
            return
        }

        motionManager.stopDeviceMotionUpdates()

        motionManager.deviceMotionUpdateInterval = 1.0 / 20.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self else { return }
            guard motion != nil else { return }

            // Motion-Updates speisen nur die Blickrichtungs-Anzeige, nie die Position.
            let now = Date().timeIntervalSince1970
            self.updateDisplayedUserHeading(
                movementHeading: self.recentReliableMovementHeading(at: now),
                movementHeadingIsFresh: false
            )
        }
    }

    private func startHeadingUpdatesIfNeeded() {
        let authorized = locationManager.authorizationStatus == .authorizedAlways
            || locationManager.authorizationStatus == .authorizedWhenInUse

        guard trackingMode == .beacon, authorized, CLLocationManager.headingAvailable() else {
            stopHeadingUpdates()
            return
        }

        locationManager.headingFilter = 1
        locationManager.headingOrientation = .portrait

        guard !isUpdatingHeading else {
            return
        }

        locationManager.startUpdatingHeading()
        isUpdatingHeading = true
    }

    private func stopHeadingUpdates() {
        guard isUpdatingHeading else {
            return
        }

        locationManager.stopUpdatingHeading()
        isUpdatingHeading = false
    }

    private func mapHeadingRadians(from headingDegrees: CLLocationDirection) -> Float {
        let bearingRadians = Float(headingDegrees) * .pi / 180
        // Unsere Karten-/Routen-Geometrie verwendet Bildschirmkoordinaten:
        // 0 rad zeigt nach unten, +pi zeigt nach oben. Ein Nord-Heading (0 Grad)
        // muss deshalb auf +pi abgebildet werden.
        return normalizeAngle(.pi - bearingRadians)
    }

    private func updateDisplayedUserHeading(movementHeading: Float?, movementHeadingIsFresh: Bool) {
        let headingReliableNow = rawDeviceHeadingRadians != nil
            && latestHeadingAccuracyDegrees >= 0
            && latestHeadingAccuracyDegrees <= reliableHeadingAccuracyThreshold
        if isUserHeadingReliable != headingReliableNow {
            isUserHeadingReliable = headingReliableNow
        }

        let preferredHeading =
            alignedDeviceHeadingInMapCoordinates()
            ?? (movementHeadingIsFresh ? movementHeading : nil)
            ?? movementHeading
            ?? smoothedDisplayHeadingRadians

        guard let preferredHeading else {
            isUserHeadingReliable = false
            return
        }

        if let current = smoothedDisplayHeadingRadians {
            let delta = normalizeAngle(preferredHeading - current)
            smoothedDisplayHeadingRadians = normalizeAngle(current + delta * headingDisplaySmoothingAlpha)
        } else {
            smoothedDisplayHeadingRadians = preferredHeading
        }

        publishUserHeading(smoothedDisplayHeadingRadians)
    }

    /// Mindestaenderung der angezeigten Blickrichtung (1 Grad), damit die Karte nicht bei jedem Tick neu zeichnet.
    private static let minimumPublishedHeadingChangeRadians: Float = .pi / 180

    private func publishUserHeading(_ heading: Float?) {
        switch (userHeadingRadians, heading) {
        case (nil, nil):
            return
        case let (current?, new?):
            guard abs(normalizeAngle(new - current)) >= Self.minimumPublishedHeadingChangeRadians else { return }
        default:
            break
        }
        userHeadingRadians = heading
    }

    private func alignedDeviceHeadingInMapCoordinates() -> Float? {
        rawDeviceHeadingRadians
    }

    private func recentReliableMovementHeading(at timestamp: TimeInterval) -> Float? {
        guard let lastHeadingRadians,
              let lastHeadingTimestamp,
              timestamp - lastHeadingTimestamp <= headingReliabilityTimeout else {
            return nil
        }

        return lastHeadingRadians
    }

    private func handleRangedIBeacons(_ rangedBeacons: [CLBeacon], timestamp: TimeInterval) {
        lastIBeaconRangingUpdateAt = timestamp
        // Keep the general BLE scan running in parallel so store beacons with
        // a different UUID can still be discovered via manufacturer data.

        for rangedBeacon in rangedBeacons {
            let identity = BeaconIdentity(
                uuid: rangedBeacon.uuid,
                major: rangedBeacon.major.uint16Value,
                minor: rangedBeacon.minor.uint16Value
            )
            appendDebugLog(
                "iBeacon geranged uuid=\(identity.uuidLookupKey) major=\(identity.major) minor=\(identity.minor) rssi=\(rangedBeacon.rssi)",
                key: "ranged-ibeacon-\(identity.uuidLookupKey)",
                minInterval: 2
            )
            handleStoreBeacon(identity, rssi: rangedBeacon.rssi < 0 ? rangedBeacon.rssi : minimumStoreLookupRSSI)

            guard let beaconName = matchBeacon(identity) else {
                #if DEBUG
                NavigationRecorder.shared.recordUnmatchedBeacon(
                    major: rangedBeacon.major.intValue,
                    minor: rangedBeacon.minor.intValue,
                    rssi: rangedBeacon.rssi,
                    at: timestamp
                )
                #endif
                continue
            }

            #if DEBUG
            NavigationRecorder.shared.recordRanging(
                beacon: beaconName,
                rssi: rangedBeacon.rssi,
                accuracy: rangedBeacon.accuracy,
                proximity: BeaconProximityClass(rangedBeacon.proximity),
                at: timestamp
            )
            #endif
            // Nur speichern: Position wird ausschliesslich vom Timer geloest.
            positioningStrategy?.observe(
                BeaconObservation(
                    t: timestamp,
                    beacon: beaconName,
                    source: .ranging,
                    rssi: rangedBeacon.rssi,
                    accuracy: rangedBeacon.accuracy,
                    proximity: BeaconProximityClass(rangedBeacon.proximity)
                )
            )
        }
    }

    /// Zuordnung ueber die gemeinsame Implementierung `BeaconCatalog.match` (exakt, sonst Fallback innerhalb derselben UUID).
    /// Nicht zugeordnete Identitaeten werden gezaehlt (`unmatchedBeaconCounts`), Fallback-Treffer einmal je Identitaet geloggt.
    private func matchBeacon(_ identity: BeaconIdentity) -> String? {
        let match = BeaconCatalog(beacons: beacons).match(identity)
        switch match {
        case .exact(let name):
            return name
        case .fallback(let name):
            appendDebugLog(
                "iBeacon per Nummern-Fallback zugeordnet uuid=\(identity.uuidLookupKey) major=\(identity.major) minor=\(identity.minor) -> \(name)",
                key: "ibeacon-fallback-\(identity.uuidLookupKey)-\(identity.major)-\(identity.minor)",
                minInterval: 3600
            )
            return name
        case .unmatched:
            unmatchedBeaconCounts[identity, default: 0] += 1
            let top = unmatchedBeaconCounts
                .sorted { $0.value != $1.value ? $0.value > $1.value : ($0.key.major, $0.key.minor) < ($1.key.major, $1.key.minor) }
                .prefix(5)
                .map { "\($0.key.uuidLookupKey.prefix(8))/\($0.key.major)/\($0.key.minor)=\($0.value)" }
                .joined(separator: ", ")
            appendDebugLog("Nicht zugeordnete iBeacons (Top 5): \(top)", key: "unmatched-ibeacons", minInterval: 10)
            return nil
        }
    }

    private func normalizeAngle(_ angle: Float) -> Float {
        var value = angle
        while value > .pi {
            value -= 2 * .pi
        }
        while value < -.pi {
            value += 2 * .pi
        }
        return value
    }

    private func trailingInteger(in value: String) -> Int? {
        let digits = value.reversed().prefix { $0.isNumber }.reversed()
        guard !digits.isEmpty else {
            return nil
        }
        return Int(String(digits))
    }

    /// Release-Builds protokollieren hier nichts (Task 11.3); die Nachricht wird dort nicht einmal aufgebaut.
    private func appendDebugLog(
        _ message: @autoclosure () -> String,
        key: String? = nil,
        minInterval: TimeInterval = 0
    ) {
        #if DEBUG
        let now = Date()
        let text = message()

        let publish = {
            if let key, minInterval > 0 {
                let timestamp = now.timeIntervalSince1970
                if let last = self.lastDebugLogAtByKey[key], timestamp - last < minInterval {
                    return
                }
                self.lastDebugLogAtByKey[key] = timestamp
            }

            let line = "\(Self.debugTimestampFormatter.string(from: now)) \(text)"
            self.debugLogLines.append(line)
            if self.debugLogLines.count > self.debugLogLimit {
                self.debugLogLines.removeFirst(self.debugLogLines.count - self.debugLogLimit)
            }
            AppLog.positioning.debug("\(line, privacy: .private)")
        }

        if Thread.isMainThread {
            publish()
        } else {
            DispatchQueue.main.async(execute: publish)
        }
        #endif
    }

    private func bluetoothStateDescription(_ state: CBManagerState) -> String {
        switch state {
        case .unknown: return "unknown"
        case .resetting: return "resetting"
        case .unsupported: return "unsupported"
        case .unauthorized: return "unauthorized"
        case .poweredOff: return "poweredOff"
        case .poweredOn: return "poweredOn"
        @unknown default: return "unknown(\(state.rawValue))"
        }
    }

    private func locationAuthorizationDescription(_ status: CLAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: return "notDetermined"
        case .restricted: return "restricted"
        case .denied: return "denied"
        case .authorizedAlways: return "authorizedAlways"
        case .authorizedWhenInUse: return "authorizedWhenInUse"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    // MARK: - Store detection

    private func handleStoreBeacon(_ identity: BeaconIdentity, rssi: Int) {
        let key = identity.uuidLookupKey
        guard rssi >= minimumStoreLookupRSSI, key != pendingStoreLookupIdentityKey, key != activeStoreBeaconIdentityKey else { return }
        if key == lastFailedStoreLookupIdentityKey, let lastFailedStoreLookupAt,
           Date().timeIntervalSince1970 - lastFailedStoreLookupAt < storeLookupFailureCooldown { return }

        pendingStoreLookupIdentityKey = key
        appendDebugLog("Store-Lookup startet uuid=\(key) rssi=\(rssi)")
        Task {
            defer { if pendingStoreLookupIdentityKey == key { pendingStoreLookupIdentityKey = nil } }
            do {
                if let detection = try await storeDetection.store(for: identity) {
                    await useDetectedStore(detection.store, identityKey: key)
                } else {
                    appendDebugLog("Store-Lookup HTTP 404 uuid=\(key)")
                    startStoreLookupCooldown(for: key)
                    activeStoreBeaconIdentityKey = nil
                    storeContext.leaveDetectedStore()
                }
            } catch {
                // No cooldown: the next sample tries again.
                AppLog.network.error("Store-Detection fehlgeschlagen: \(error.localizedDescription, privacy: .private)")
                appendDebugLog("Store-Lookup Fehler: \(error)")
            }
        }
    }

    /// Profile `full` opens the store; profile `pilot` only suggests it, and only while the shopper has not
    /// chosen a store in this run of the app. Not private: unit tests inject a detection without a radio.
    func useDetectedStore(_ store: MobileStoreSummary, identityKey: String) async {
        appendDebugLog("Store erkannt \(store.name)")
        activeStoreBeaconIdentityKey = identityKey
        lastFailedStoreLookupIdentityKey = nil
        lastFailedStoreLookupAt = nil
        guard storeContext.activeStore?.id != store.id else { return }

        guard AppEnvironment.allowsExtendedFeatures else {
            if storeContext.acceptsStoreSuggestion { suggestedStore = store }
            return
        }
        await storeContext.select(store, origin: .beacon).value
        if case .failed(let failed, _) = storeContext.selection, failed.id == store.id {
            activeStoreBeaconIdentityKey = nil
            startStoreLookupCooldown(for: identityKey)
        }
    }

    func dismissSuggestedStore() {
        suggestedStore = nil
    }

    private func startStoreLookupCooldown(for key: String) {
        lastFailedStoreLookupIdentityKey = key
        lastFailedStoreLookupAt = Date().timeIntervalSince1970
    }

    // MARK: - Floor plan from StoreContext

    private func use(_ layout: ActiveLayout) {
        if layout.store?.id != storeOfPosition {
            // Metres on the old floor mean nothing on the new one.
            storeOfPosition = layout.store?.id
            manualPositionHolds = false
            setPosition(nil)
        }
        beacons = buildBeacons(from: layout.data.elements)
        appendDebugLog(
            "Layout shop=\(layout.data.shopName) grid=\(layout.floor.width)x\(layout.floor.height) shelves=\(layout.floor.elements.count) beacons=\(beacons.count) source=\(layout.source)"
        )
        unmatchedBeaconCounts.removeAll()
        clearBeaconMeasurements()
        #if DEBUG
        if let entrance = layout.graph.entrance {
            let unreachable = layout.graph.graph.unreachableShelves(in: layout.floor.elements, from: entrance)
            if !unreachable.isEmpty {
                let described = unreachable.map { "\($0.id)(\($0.label ?? "-"))" }
                appendDebugLog("Unerreichbare Regale: \(described.joined(separator: ", "))")
            }
        }
        NavigationRecorder.shared.recordLayout(
            id: layout.data.layoutId, revision: layout.revision, shopName: layout.data.shopName
        )
        #endif
        updatePositioningStrategy(for: layout.graph)
        rangingConstraints = buildRangingConstraints()
        shadowPositioning?.setLayout(layout.data, revision: layout.revision)
        configureBeaconScanningForCurrentMode()
    }

    private func buildBeacons(from elements: [LayoutElement]) -> [IndooroBeacon] {
        elements
            .filter { $0.type == "beacon" }
            .compactMap { element in
                guard let name = element.beaconId else { return nil }
                let fallbackIdentityNumber = trailingInteger(in: name)
                return IndooroBeacon(
                    id: String(element.id),
                    name: name,
                    beaconUUID: beaconUUID(for: element),
                    beaconMajor: beaconMajor(for: element, fallbackNumber: fallbackIdentityNumber),
                    beaconMinor: beaconMinor(for: element, fallbackNumber: fallbackIdentityNumber),
                    referenceRSSIDBm: element.measuredPowerDbm.map(Double.init),
                    positionX: element.x,
                    positionY: element.y
                )
            }
    }

    private func refreshStoreDetectionBeaconsIfNeeded(force: Bool = false) {
        if isLoadingStoreDetectionBeacons {
            return
        }

        let now = Date().timeIntervalSince1970
        if !force,
           let lastStoreDetectionBeaconRefreshAt,
           now - lastStoreDetectionBeaconRefreshAt < storeDetectionRefreshInterval {
            return
        }

        isLoadingStoreDetectionBeacons = true
        lastStoreDetectionBeaconRefreshAt = now
        Task {
            defer { isLoadingStoreDetectionBeacons = false }
            do {
                let uuids = try await storeDetection.detectionUUIDs()
                appendDebugLog("Store-Beacon-Identities geladen count=\(uuids.count)")
                guard !uuids.isEmpty, uuids != storeDetectionIBeaconUUIDs else { return }
                storeDetectionIBeaconUUIDs = uuids
                rangingConstraints = buildRangingConstraints()
                configureBeaconScanningForCurrentMode()
            } catch {
                appendDebugLog("Store-Beacon-Identities Fehler: \(error)")
            }
        }
    }

    /// Baut den Schaetzer beim ersten Layout ueber die Registry und konfiguriert ihn danach nur um: Messspeicher
    /// und Messungen bleiben erhalten (wie vorher der langlebige Speicher bei jedem Pipeline-Neubau).
    private func updatePositioningStrategy(for layout: LayoutGraphSnapshot) {
        let context = PositioningStrategyContext(
            beacons: beacons.map { (name: $0.name, point: SIMD2<Float>(Float($0.positionX), Float($0.positionY))) },
            graph: layout.graph,
            bounds: layout.bounds,
            config: navigationConfig,
            referenceRSSI: BeaconCatalog(beacons: beacons).referenceRSSI
        )
        if let positioningStrategy {
            positioningStrategy.reconfigure(context)
            return
        }
        do {
            positioningStrategy = try PositioningStrategyRegistry.make(id: AppEnvironment.positioningStrategyID, context: context)
        } catch {
            // `AppEnvironment` liefert nur registrierte Ids; Rueckfall auf die bisherige Pipeline.
            appendDebugLog("Positionierungsstrategie nicht erstellbar: \(error)")
            positioningStrategy = try? PositioningStrategyRegistry.make(id: .trilateration, context: context)
        }
    }

    /// DEBUG-Einstellung „Positionierungsstrategie“: baut den Schaetzer neu, wenn die Auswahl nicht zur laufenden
    /// Strategie passt. Ohne Einstellung bleibt `trilateration`; der Vergleich kostet nur einen UserDefaults-Lesezugriff je Tick.
    private func applyPositioningStrategyChoiceIfNeeded() {
        #if DEBUG
        guard let current = positioningStrategy, let layout = storeContext.layout else { return }
        let wanted = AppEnvironment.positioningStrategyID
        guard wanted != current.id else { return }
        appendDebugLog("Positionierungsstrategie: \(current.id.rawValue) -> \(wanted.rawValue)")
        positioningStrategy = nil
        updatePositioningStrategy(for: layout.graph)
        #endif
    }

    private func beaconUUID(for element: LayoutElement) -> UUID? {
        BeaconUUIDNormalizer.uuid(from: element.beaconUUID)
    }

    private func beaconMajor(for element: LayoutElement, fallbackNumber: Int?) -> UInt16? {
        if let beaconMajor = element.beaconMajor {
            return UInt16(clamping: beaconMajor)
        }

        guard let fallbackNumber else {
            return nil
        }
        return UInt16(clamping: fallbackNumber)
    }

    private func beaconMinor(for element: LayoutElement, fallbackNumber: Int?) -> UInt16? {
        if let beaconMinor = element.beaconMinor {
            return UInt16(clamping: beaconMinor)
        }

        guard let fallbackNumber else {
            return nil
        }
        return UInt16(clamping: fallbackNumber)
    }

    private func buildRangingConstraints() -> [CLBeaconIdentityConstraint] {
        struct ConstraintKey: Hashable {
            let uuid: UUID
            let major: UInt16?
        }

        let layoutKeys = Set(
            beacons.compactMap { beacon -> ConstraintKey? in
                guard let uuid = beacon.beaconUUID else {
                    return nil
                }
                return ConstraintKey(uuid: uuid, major: beacon.beaconMajor)
            }
        )
        let storeDetectionKeys = Set(
            storeDetectionIBeaconUUIDs.map { uuid in
                ConstraintKey(uuid: uuid, major: nil)
            }
        )
        var keys = layoutKeys.union(storeDetectionKeys)
        let uuidWideConstraints = Set(keys.compactMap { key in
            key.major == nil ? key.uuid : nil
        })
        keys = keys.filter { key in
            key.major == nil || !uuidWideConstraints.contains(key.uuid)
        }

        let constraints = keys
            .sorted {
                if $0.uuid.uuidString == $1.uuid.uuidString {
                    return ($0.major ?? 0) < ($1.major ?? 0)
                }
                return $0.uuid.uuidString < $1.uuid.uuidString
            }
            .map { key in
                if let major = key.major {
                    return CLBeaconIdentityConstraint(uuid: key.uuid, major: major)
                }
                return CLBeaconIdentityConstraint(uuid: key.uuid)
            }
        appendDebugLog(
            "iBeacon-Constraints gebaut layout=\(layoutKeys.count) storeDetection=\(storeDetectionKeys.count) total=\(constraints.count)",
            key: "ranging-constraints",
            minInterval: 2
        )
        return constraints
    }

    // MARK: - RSSI helpers

    private func requestLocationAuthorizationIfNeeded() {
        locationAuthorization = locationManager.authorizationStatus
        #if DEBUG
        if Self.isUITesting { return }
        #endif
        guard trackingMode == .beacon else { return }
        guard CLLocationManager.locationServicesEnabled() else {
            navigationStatusMessage = "Ortungsdienste sind deaktiviert. iBeacon-Ranging braucht Standortfreigabe."
            appendDebugLog("Location Services deaktiviert")
            return
        }

        appendDebugLog("Location Auth: \(locationAuthorizationDescription(locationManager.authorizationStatus))")
        switch locationManager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            configureBeaconScanningForCurrentMode()
            startHeadingUpdatesIfNeeded()
        case .notDetermined:
            appendDebugLog("Location Auth wird angefragt")
            locationManager.requestWhenInUseAuthorization()
        case .restricted, .denied:
            navigationStatusMessage = "Bitte Standortfreigabe erlauben, damit iBeacon-Ranging funktioniert."
            appendDebugLog("Location Auth fehlt: \(locationAuthorizationDescription(locationManager.authorizationStatus))")
            stopHeadingUpdates()
        @unknown default:
            break
        }
    }

    private func configureIBeaconRangingForCurrentMode() {
        guard preferIBeaconRanging else {
            stopIBeaconRanging()
            return
        }

        let authorized = locationManager.authorizationStatus == .authorizedAlways
            || locationManager.authorizationStatus == .authorizedWhenInUse

        guard trackingMode == .beacon, authorized, !rangingConstraints.isEmpty else {
            appendDebugLog(
                "iBeacon-Ranging nicht gestartet mode=\(trackingMode.rawValue) authorized=\(authorized) constraints=\(rangingConstraints.count)",
                key: "ranging-not-started",
                minInterval: 5
            )
            stopIBeaconRanging()
            return
        }

        startIBeaconRanging()
    }

    private func startIBeaconRanging() {
        if isRangingIBeacons || !activeRangingConstraints.isEmpty {
            for constraint in activeRangingConstraints {
                locationManager.stopRangingBeacons(satisfying: constraint)
            }
        }

        for constraint in rangingConstraints {
            locationManager.startRangingBeacons(satisfying: constraint)
        }
        activeRangingConstraints = rangingConstraints
        isRangingIBeacons = !rangingConstraints.isEmpty
        appendDebugLog("iBeacon-Ranging gestartet constraints=\(rangingConstraints.count)")
    }

    private func stopIBeaconRanging() {
        guard isRangingIBeacons || !activeRangingConstraints.isEmpty else {
            return
        }

        for constraint in activeRangingConstraints {
            locationManager.stopRangingBeacons(satisfying: constraint)
        }
        activeRangingConstraints.removeAll()
        isRangingIBeacons = false
        lastIBeaconRangingUpdateAt = nil
        appendDebugLog("iBeacon-Ranging gestoppt")
    }

    private func configureBeaconScanningForCurrentMode() {
        configureIBeaconRangingForCurrentMode()
        startHeadingUpdatesIfNeeded()

        guard let centralManager else {
            appendDebugLog("BLE Scan nicht konfiguriert: CentralManager nil", key: "central-nil", minInterval: 5)
            return
        }
        guard centralManager.state == .poweredOn else {
            appendDebugLog(
                "BLE Scan nicht gestartet: state=\(bluetoothStateDescription(centralManager.state))",
                key: "central-state-\(centralManager.state.rawValue)",
                minInterval: 5
            )
            stopBeaconScan()
            return
        }

        switch trackingMode {
        case .beacon:
            startBeaconScan()
        case .debugNoBeacons:
            stopBeaconScan()
            stopHeadingUpdates()
        #if DEBUG
        case .simulated:
            stopBeaconScan()
            stopHeadingUpdates()
        #endif
        }
    }

    private func startBeaconScan() {
        guard let centralManager else {
            return
        }
        guard !isScanningBeacons else {
            return
        }

        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        isScanningBeacons = true
        appendDebugLog("BLE Scan gestartet")
    }

    private func stopBeaconScan() {
        guard isScanningBeacons else {
            return
        }
        centralManager?.stopScan()
        isScanningBeacons = false
        appendDebugLog("BLE Scan gestoppt")
    }

    private func clearBeaconMeasurements() {
        for index in beacons.indices {
            beacons[index].rssi = 0
            beacons[index].distance = 0
            beacons[index].lastSeenAt = nil
            beacons[index].measurementQuality = 0
        }
        positioningStrategy?.reset()
        lastIBeaconRangingUpdateAt = nil
        lastHeadingRadians = nil
        lastHeadingTimestamp = nil
        smoothedDisplayHeadingRadians = nil
        publishUserHeading(nil)
        isUserHeadingReliable = false
    }

    // MARK: - CBCentralManagerDelegate

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String : Any], rssi RSSI: NSNumber) {
        guard trackingMode == .beacon else {
            return
        }

        let value = RSSI.intValue
        if value == 127 || value == 0 {
            return
        }

        let timestamp = Date().timeIntervalSince1970
        let txPowerLevel = (advertisementData[CBAdvertisementDataTxPowerLevelKey] as? NSNumber)?.floatValue
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "Unknown"
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data

        appendDebugLog(
            "BLE Advertisement name=\(name) rssi=\(value) manufacturerBytes=\(manufacturerData?.count ?? 0)",
            key: "ble-advertisement-\(name)",
            minInterval: 4
        )

        var advertisedIdentity: BeaconIdentity?
        if let manufacturerData,
           let parsed = IBeaconAdvertisement.parse(manufacturerData) {
            advertisedIdentity = parsed.identity
            let storeBeacon = parsed.identity
            appendDebugLog(
                "iBeacon Manufacturer erkannt uuid=\(storeBeacon.uuidLookupKey) major=\(storeBeacon.major) minor=\(storeBeacon.minor) rssi=\(value) measuredPower=\(parsed.measuredPowerDBm.map(String.init) ?? "-")",
                key: "ibeacon-\(storeBeacon.uuidLookupKey)",
                minInterval: 2
            )
            handleStoreBeacon(storeBeacon, rssi: value)

            if let matchedBeaconName = matchBeacon(parsed.identity) {
                recordBeaconSample(
                    name: matchedBeaconName,
                    rssi: value,
                    timestamp: timestamp,
                    txPower: txPowerLevel,
                    measuredPower: parsed.measuredPowerDBm
                )
                return
            }
            #if DEBUG
            NavigationRecorder.shared.recordUnmatchedBeacon(
                major: Int(storeBeacon.major),
                minor: Int(storeBeacon.minor),
                rssi: value,
                at: timestamp
            )
            #endif
            appendDebugLog(
                "iBeacon passt zu keinem Beacon im aktiven Layout uuid=\(storeBeacon.uuidLookupKey) major=\(storeBeacon.major) minor=\(storeBeacon.minor)",
                key: "ibeacon-no-layout-match-\(storeBeacon.uuidLookupKey)",
                minInterval: 5
            )
        } else if let manufacturerData {
            appendDebugLog(
                "ManufacturerData nicht als iBeacon erkannt bytes=\(manufacturerData.count) prefix=\(manufacturerData.prefix(8).map { String(format: "%02X", $0) }.joined())",
                key: "manufacturer-not-ibeacon",
                minInterval: 5
            )
        }

        // Name-Pfad nur fuer Frames ohne iBeacon-Identitaet: ein Frame mit nicht zugeordneter Identitaet endet hier.
        guard BeaconCatalog.acceptsNamePath(identity: advertisedIdentity) else {
            return
        }

        if name.contains("Indooro") {
            appendDebugLog(
                "Indooro Name-Match ohne iBeacon-Identitaet name=\(name) rssi=\(value)",
                key: "indooro-name-\(name)",
                minInterval: 4
            )
            recordBeaconSample(
                name: name,
                rssi: value,
                timestamp: timestamp,
                txPower: txPowerLevel,
                measuredPower: nil
            )
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        appendDebugLog("Bluetooth State: \(bluetoothStateDescription(central.state))")
        configureBeaconScanningForCurrentMode()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        appendDebugLog("Location Auth changed: \(locationAuthorizationDescription(manager.authorizationStatus))")
        requestLocationAuthorizationIfNeeded()
        startHeadingUpdatesIfNeeded()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        guard trackingMode == .beacon else {
            return
        }

        guard newHeading.headingAccuracy >= 0 else {
            latestHeadingAccuracyDegrees = -1
            rawDeviceHeadingRadians = nil
            updateDisplayedUserHeading(
                movementHeading: lastHeadingRadians,
                movementHeadingIsFresh: false
            )
            return
        }

        let headingDegrees = newHeading.trueHeading >= 0
            ? newHeading.trueHeading
            : newHeading.magneticHeading
        #if DEBUG
        NavigationRecorder.shared.recordHeading(
            degrees: headingDegrees,
            accuracy: newHeading.headingAccuracy,
            at: Date().timeIntervalSince1970
        )
        #endif

        latestHeadingAccuracyDegrees = newHeading.headingAccuracy
        rawDeviceHeadingRadians = mapHeadingRadians(from: headingDegrees)

        updateDisplayedUserHeading(
            movementHeading: lastHeadingRadians,
            movementHeadingIsFresh: false
        )
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        guard trackingMode == .beacon else {
            return false
        }

        guard let heading = manager.heading else {
            return true
        }

        return heading.headingAccuracy < 0
            || heading.headingAccuracy > calibrationPromptHeadingAccuracyThreshold
    }

    func locationManager(
        _ manager: CLLocationManager,
        didRange beacons: [CLBeacon],
        satisfying constraint: CLBeaconIdentityConstraint
    ) {
        guard trackingMode == .beacon else {
            return
        }

        appendDebugLog(
            "iBeacon-Ranging Callback count=\(beacons.count)",
            key: "ranging-callback",
            minInterval: 3
        )
        handleRangedIBeacons(beacons, timestamp: Date().timeIntervalSince1970)
    }

    func locationManager(
        _ manager: CLLocationManager,
        didFailRangingFor constraint: CLBeaconIdentityConstraint,
        error: Error
    ) {
        if navigationStatusMessage == nil {
            navigationStatusMessage = "iBeacon-Ranging fehlgeschlagen: \(error.localizedDescription)"
        }
        appendDebugLog("iBeacon-Ranging Fehler: \(error.localizedDescription)")
    }

    private func recordBeaconSample(name: String, rssi: Int, timestamp: TimeInterval, txPower: Float?, measuredPower: Int?) {
        positioningStrategy?.observe(
            BeaconObservation(
                t: timestamp,
                beacon: name,
                source: .rssi,
                rssi: rssi,
                txPower: txPower,
                measuredPower: measuredPower
            )
        )
        #if DEBUG
        // Die Aufnahme traegt die wirksame Referenz (gueltiges Measured-Power-Byte vor Sendepegel), damit der Replay
        // dieselbe Referenz-RSSI waehlt wie die App (Vorrang 2 vor 3).
        let effectiveTxPower = measuredPower.flatMap { ReferenceRSSI.isValidMeasuredPower($0) ? Float($0) : nil } ?? txPower
        NavigationRecorder.shared.recordRSSI(beacon: name, rssi: rssi, txPower: effectiveTxPower, at: timestamp)
        #endif
    }
}

private extension BeaconProximityClass {
    init(_ proximity: CLProximity) {
        switch proximity {
        case .immediate: self = .immediate
        case .near: self = .near
        case .far: self = .far
        case .unknown: self = .unknown
        @unknown default: self = .unknown
        }
    }
}
