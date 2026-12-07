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

/// Zielwunsch von BeaconManager (Produkt-Ziel, Storewechsel) an die Navigations-Session.
enum NavigationTargetRequest {
    case set(SIMD2<Float>)
    case clear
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

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beacon:
            return "Mit Ortung"
        case .debugNoBeacons:
            return "Ohne Ortung"
        }
    }
}

enum StoreLayoutActivationSource: Equatable, Sendable {
    case beacon
    case manual
}

private enum LayoutLoadingError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case emptyData
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Die Layout-Antwort ist ungueltig."
        case .httpStatus(let statusCode):
            return "Der Server antwortete mit Status \(statusCode)."
        case .emptyData:
            return "Der Server hat kein Layout zurueckgegeben."
        case .decodingFailed:
            return "Das Layout konnte nicht decodiert werden."
        }
    }
}

private struct LayoutEnvelope: Decodable {
    let layout: LayoutData?
    let data: LayoutData?
    let current: LayoutData?
    let version: LayoutData?
}

private struct LayoutHistoryEnvelope: Decodable {
    let versions: [LayoutVersionSummary]?
    let history: [LayoutVersionSummary]?
    let items: [LayoutVersionSummary]?
    let data: [LayoutVersionSummary]?
}

/// Persistierbare Kopie von `MobileStoreSummary` (dort nur `Decodable`), fuer den Offline-Start.
private struct PersistedStoreSummary: Codable {
    let id: UUID
    let storeCode: String
    let name: String
    let city: String
    let street: String?
    let zipCode: String?
    let country: String?
    let latitude: Double?
    let longitude: Double?

    init(_ store: MobileStoreSummary) {
        id = store.id
        storeCode = store.storeCode
        name = store.name
        city = store.city
        street = store.street
        zipCode = store.zipCode
        country = store.country
        latitude = store.latitude
        longitude = store.longitude
    }

    var store: MobileStoreSummary {
        MobileStoreSummary(
            id: id,
            storeCode: storeCode,
            name: name,
            city: city,
            street: street,
            zipCode: zipCode,
            country: country,
            latitude: latitude,
            longitude: longitude
        )
    }
}

final class BeaconManager: NSObject, ObservableObject, CBCentralManagerDelegate, CLLocationManagerDelegate {
    // MARK: - Public state

    @Published var beacons: [IndooroBeacon] = []
    @Published var shelves: [LayoutElement] = []
    @Published var gridWidth: Double = 15.0
    @Published var gridHeight: Double = 20.0

    @Published var rawUserPosition: CGPoint?
    @Published var userPosition: CGPoint?
    /// Vertrauenswuerdigkeit von `userPosition` (Solver-Tick oder manuell gesetzte Position).
    @Published private(set) var isPositionTrusted = false
    @Published var userHeadingRadians: Float?
    @Published var isUserHeadingReliable = false

    @Published var navigationStatusMessage: String?
    @Published var manualCalibrationEvent: ManualCalibrationEvent?


    @Published var tapSetsTarget = true
    @Published private(set) var trackingMode: TrackingMode = .debugNoBeacons
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var locationAuthorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var layoutHistory: [LayoutVersionSummary] = []
    @Published private(set) var isLoadingLayoutHistory = true
    @Published private(set) var isLoadingLayout = true
    @Published private(set) var selectedLayoutMode: LayoutSelectionMode = .currentServer
    @Published private(set) var selectedLayoutId: String?
    @Published private(set) var selectedLayoutName = "Aktuelles Server-Layout"
    @Published private(set) var activeLayoutDescription = "Bundle-Layout aktiv"
    /// true, wenn das angewendete Layout ein Server-Fallback oder eine Offline-Kopie ist (Warnhinweis im Header).
    @Published private(set) var appliedLayoutIsFallback = false
    @Published private(set) var layoutRevision = 0
    @Published private(set) var detectedStore: MobileStoreSummary?
    @Published private(set) var activeLayoutStore: MobileStoreSummary?
    @Published private(set) var activeLayoutStoreSource: StoreLayoutActivationSource?
    @Published private(set) var mobileStores: [MobileStoreSummary] = []
    @Published private(set) var isLoadingMobileStores = false
    @Published private(set) var mobileStoresErrorMessage: String?
    #if DEBUG
    /// In-App-Protokoll der letzten Ortungs- und Netzwerkereignisse; nur in DEBUG-Builds, sichtbar in den Einstellungen unter „Diagnose“.
    @Published private(set) var debugLogLines: [String] = []
    #endif

    // MARK: - Config

    private var apiBase: String { AppEnvironment.apiBaseURL.absoluteString }
    private let apiClient: any APIClientProtocol = AppEnvironment.apiClient
    private let allowServerSearch = true
    private let layoutHistoryLimit = 12
    private let selectedLayoutModeDefaultsKey = "selectedLayoutMode"
    private let selectedLayoutIdDefaultsKey = "selectedLayoutId"
    private let lastSelectedStoreIDDefaultsKey = "lastSelectedStoreID"
    private let lastSelectedStoreSummaryDefaultsKey = "lastSelectedStoreSummary"
    private let layoutCache = LayoutCacheStore()
    private let fixedTargetCategory: String? = nil
    private let preferIBeaconRanging = true
    private let minimumStoreLookupRSSI = -95
    private let storeLookupFailureCooldown: TimeInterval = 15
    private let storeLayoutFailureStatusMessage = "Store erkannt, Layout konnte nicht geladen werden."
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
    private var layoutLoadGeneration = 0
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

    private static let offlineCopyDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_AT")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: - Stabilized navigation pipeline

    private let navigationConfig = StabilizedNavigationConfig.default

    /// Ausgang zur Navigations-Session (Abonnement in `NavigationSession.attach`).
    let navigationSamples = PassthroughSubject<NavigationSample, Never>()
    let navigationTargetRequests = PassthroughSubject<NavigationTargetRequest, Never>()
    let manualCalibrations = PassthroughSubject<ManualCalibrationEvent, Never>()
    /// Wird einmal je Layout-Revision gebaut und von Session und Planer nur gelesen.
    private(set) var navigationGraphSnapshot: LayoutGraphSnapshot?
    var navigationGraph: IndoorGraph? { navigationGraphSnapshot?.graph }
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

    private var mapBounds: CGRect {
        CGRect(x: 0, y: 0, width: gridWidth, height: gridHeight)
    }

    var detectedStoreName: String? {
        detectedStore?.name
    }

    /// Filialcode der aktuell wirksamen Filiale (aktives Layout, sonst erkannte Filiale).
    var effectiveStoreCode: String? {
        ProductEndpoint.normalizedStoreCode((activeLayoutStore ?? detectedStore)?.storeCode)
    }

    var activeLayoutStoreName: String? {
        activeLayoutStore?.name
    }

    var isActiveLayoutFromDetectedStore: Bool {
        activeLayoutStore != nil && activeLayoutStoreSource == .beacon
    }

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

    init(dependencies: AppDependencies = .live) {
        super.init()
        appendDebugLog("BeaconManager init")
        #if DEBUG
        if Self.isUITesting {
            // UI-Tests (add-ios-pilot-ui-tests): ohne Ortung starten, keine Berechtigungsdialoge.
            trackingMode = .debugNoBeacons
        }
        NavigationRecorder.shared.layoutProvider = { [weak self] in self?.currentLayoutRecord }
        #endif
        if AppEnvironment.isShadowPositioningEnabled {
            shadowPositioning = ShadowPositioning(dependencies: dependencies, legacyPosition: { [weak self] in self?.userPosition })
        }
        loadBundleLayoutFallback()
        startMotionUpdates()

        locationManager.delegate = self
        locationManager.pausesLocationUpdatesAutomatically = true
        locationAuthorization = locationManager.authorizationStatus
        startUpdateTimer()
        refreshStoreDetectionBeaconsIfNeeded(force: true)
        restorePersistedLayoutSelection()
        refreshLayoutHistory()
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
            revision: layoutRevision,
            shopName: activeLayoutStoreName ?? selectedLayoutName
        )
    }
    #endif

    // MARK: - Public controls

    func setTargetProduct(_ product: Product?) {
        guard allowServerSearch, let product else {
            navigationTargetRequests.send(.clear)
            return
        }

        if let shelf = shelves.first(where: { $0.matchesProductLayoutCode(product.layoutCode) }) {
            let tx = shelf.x + (shelf.width ?? 1) / 2
            let ty = shelf.y + (shelf.height ?? 1) / 2
            navigationTargetRequests.send(.set(SIMD2<Float>(Float(tx), Float(ty))))
        } else {
            AppLog.positioning.warning("Kein Regal gefunden fuer \(product.name, privacy: .private) (Code: \(product.layoutCode, privacy: .private))")
            navigationTargetRequests.send(.clear)
        }
    }



    func clearDebugLog() {
        #if DEBUG
        debugLogLines.removeAll()
        lastDebugLogAtByKey.removeAll()
        appendDebugLog("Debug-Protokoll geleert")
        #endif
    }

    func refreshMobileStores() {
        guard !isLoadingMobileStores else {
            return
        }

        guard let url = mobileStoresURL() else {
            mobileStoresErrorMessage = "Store-URL ungueltig"
            return
        }

        isLoadingMobileStores = true
        mobileStoresErrorMessage = nil
        appendDebugLog("Mobile-Stores Request url=\(url.absoluteString)")

        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isLoadingMobileStores = false

                switch result {
                case .success(let data):
                    do {
                        self.mobileStores = try self.decodeMobileStores(from: data)
                        self.mobileStoresErrorMessage = nil
                        self.appendDebugLog("Mobile-Stores geladen count=\(self.mobileStores.count)")
                    } catch {
                        self.mobileStores = []
                        self.mobileStoresErrorMessage = "Filialen konnten nicht decodiert werden."
                        self.appendDebugLog("Mobile-Stores Decode-Fehler: \(error.localizedDescription)")
                    }
                case .failure(let error):
                    self.mobileStoresErrorMessage = error.localizedDescription
                    self.appendDebugLog("Mobile-Stores Fehler: \(error.localizedDescription)")
                }
            }
        }
    }

    func loadStoreLayout(storeId: UUID) {
        guard let store = mobileStores.first(where: { $0.id == storeId })
            ?? [detectedStore, activeLayoutStore].compactMap({ $0 }).first(where: { $0.id == storeId }) else {
            appendDebugLog("Store-Layout manuell abgebrochen: storeId \(storeId.uuidString) nicht in mobileStores")
            return
        }

        loadStoreLayout(for: store, identityKey: nil, source: .manual)
    }

    func refreshLayoutHistory() {
        guard let url = layoutHistoryURL(limit: layoutHistoryLimit) else {
            isLoadingLayoutHistory = false
            return
        }

        isLoadingLayoutHistory = true
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }

                switch result {
                case .success(let data):
                    do {
                        let history = try self.decodeLayoutHistory(from: data)
                        self.layoutHistory = self.mergeLayoutHistory(history)
                        self.refreshSelectedLayoutPresentationIfNeeded()
                    } catch {
                        AppLog.network.error("Layout-History konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                    }
                case .failure(let error):
                    AppLog.network.error("Layout-History konnte nicht geladen werden: \(error.localizedDescription, privacy: .private)")
                }

                self.isLoadingLayoutHistory = false
            }
        }
    }

    func selectCurrentServerLayout() {
        selectedLayoutMode = .currentServer
        selectedLayoutId = nil
        selectedLayoutName = "Aktuelles Server-Layout"
        persistLayoutSelection()
        loadCurrentServerLayout()
    }

    func selectLayoutVersion(_ layoutId: String) {
        selectedLayoutMode = .version
        selectedLayoutId = layoutId
        selectedLayoutName = layoutHistory.first(where: { $0.layoutId == layoutId })?.displayName
            ?? "Version \(layoutId.prefix(8))"
        persistLayoutSelection()
        loadLayoutVersion(withId: layoutId)
    }

    func setTrackingMode(_ mode: TrackingMode) {
        guard trackingMode != mode else {
            return
        }

        trackingMode = mode

        switch mode {
        case .beacon:
            shadowPositioning?.start()
            resetManualHoldOnNextTick = true
            if centralManager == nil { centralManager = CBCentralManager(delegate: self, queue: nil) }
            requestLocationAuthorizationIfNeeded()
            configureBeaconScanningForCurrentMode()

        case .debugNoBeacons:
            shadowPositioning?.stop()
            stopIBeaconRanging()
            stopBeaconScan()
            clearBeaconMeasurements()
            tapSetsTarget = false
            // Ohne Beacons gibt es keine Solver-Position; nur eine manuelle Position bleibt vertraut.
            setPositionTrusted(manualPositionHolds)
            navigationSamples.send(
                NavigationSample(
                    projectedPosition: nil,
                    confidence: 1,
                    timestamp: Date().timeIntervalSince1970,
                    isTrusted: false
                )
            )
            DispatchQueue.main.async {
                self.navigationStatusMessage = nil
            }
        }
    }

    func setManualUserPosition(_ point: CGPoint) {
        let mapPoint = SIMD2<Float>(Float(point.x), Float(point.y))
        performManualCalibration(to: mapPoint)
    }

    func calibrateAtCurrentEstimate() {
        guard let current = userPosition ?? rawUserPosition else {
            return
        }
        setManualUserPosition(current)
    }

    // MARK: - Search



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
    private func publish(_ estimate: PositionEstimate) {
        // `lastKnown` und `unknown` sind nie vertraut (kein Punkt in diesen Ticks).
        let isTrusted = trackingMode == .beacon
            && estimate.point != nil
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
        setPositionTrusted(isTrusted || manualPositionHolds)

        if let solvedPoint = estimate.rawPoint {
            let movementHeading = estimateHeading(currentPoint: solvedPoint, timestamp: estimate.t)
            let reliableHeading = movementHeading ?? recentReliableMovementHeading(at: estimate.t)
            updateDisplayedUserHeading(
                movementHeading: reliableHeading,
                movementHeadingIsFresh: movementHeading != nil
            )

            DispatchQueue.main.async {
                self.publishRawUserPosition(CGPoint(solvedPoint))
            }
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

        if let projectedPoint = estimate.point {
            DispatchQueue.main.async {
                self.publishUserPosition(CGPoint(projectedPoint))
            }
        } else if isUnknown, !manualPositionHolds {
            // MapView zeichnet `userPosition ?? rawUserPosition`: beide leeren, sonst bleibt der alte Rohpunkt stehen.
            DispatchQueue.main.async {
                self.clearUserPositions()
            }
        }
    }

    /// Setzt `isPositionTrusted` nur bei Aenderung und immer auf dem Main-Thread.
    private func setPositionTrusted(_ trusted: Bool) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.setPositionTrusted(trusted) }
            return
        }
        if isPositionTrusted != trusted {
            isPositionTrusted = trusted
        }
    }

    /// Veroeffentlicht Positionen nur bei Aenderung, damit unveraenderte Ticks keine Views neu auswerten.
    private func publishUserPosition(_ point: CGPoint) {
        if userPosition != point {
            userPosition = point
        }
    }

    /// Zustand `unknown`: kein Marker (Main-Thread).
    private func clearUserPositions() {
        if userPosition != nil { userPosition = nil }
        if rawUserPosition != nil { rawUserPosition = nil }
    }

    private func publishRawUserPosition(_ point: CGPoint) {
        if rawUserPosition != point {
            rawUserPosition = point
        }
    }

    // MARK: - Manual calibration

    private func performManualCalibration(to mapPoint: SIMD2<Float>) {
        runManualCalibration(mapPoint)
    }

    private func runManualCalibration(_ mapPoint: SIMD2<Float>) {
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
        setPositionTrusted(true)

        // Die Session baut nur die Route zum aktiven Stopp von hier neu (Plan bleibt).
        manualCalibrations.send(event)

        DispatchQueue.main.async {
            self.publishUserPosition(CGPoint(effectivePoint))
            self.publishRawUserPosition(CGPoint(effectivePoint))
            self.publishUserHeading(nil)
            self.isUserHeadingReliable = false
            self.manualCalibrationEvent = event
        }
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
            let detectedBeacon = DetectedStoreBeacon(rangedBeacon: rangedBeacon)
            let lookupRSSI = rangedBeacon.rssi < 0 ? rangedBeacon.rssi : minimumStoreLookupRSSI
            appendDebugLog(
                "iBeacon geranged uuid=\(detectedBeacon.uuidLookupKey) major=\(detectedBeacon.major) minor=\(detectedBeacon.minor) rssi=\(rangedBeacon.rssi)",
                key: "ranged-ibeacon-\(detectedBeacon.uuidLookupKey)",
                minInterval: 2
            )
            handleDetectedStoreBeacon(detectedBeacon, rssi: lookupRSSI)

            let identity = BeaconIdentity(
                uuid: rangedBeacon.uuid,
                major: rangedBeacon.major.uint16Value,
                minor: rangedBeacon.minor.uint16Value
            )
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

    private func clamp(_ value: Float, min: Float, max: Float) -> Float {
        Swift.max(min, Swift.min(max, value))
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

    private func bodyPreview(_ data: Data?, limit: Int = 300) -> String {
        guard let data, !data.isEmpty else {
            return "<empty>"
        }

        let prefix = data.prefix(limit)
        let text = String(data: prefix, encoding: .utf8) ?? "<non-utf8 \(data.count) bytes>"
        return data.count > limit ? "\(text)..." : text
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

    private func handleDetectedStoreBeacon(_ beacon: DetectedStoreBeacon, rssi: Int) {
        guard rssi >= minimumStoreLookupRSSI else {
            appendDebugLog(
                "Store-Beacon RSSI ignoriert uuid=\(beacon.uuidLookupKey) rssi=\(rssi)",
                key: "store-rssi-low-\(beacon.uuidLookupKey)",
                minInterval: 5
            )
            return
        }

        let storeLookupKey = beacon.uuidLookupKey

        if storeLookupKey == pendingStoreLookupIdentityKey || storeLookupKey == activeStoreBeaconIdentityKey {
            appendDebugLog(
                "Store-Lookup uebersprungen uuid=\(storeLookupKey) pending/active",
                key: "store-lookup-skip-\(storeLookupKey)",
                minInterval: 5
            )
            return
        }

        if storeLookupKey == lastFailedStoreLookupIdentityKey,
           let lastFailedStoreLookupAt,
           Date().timeIntervalSince1970 - lastFailedStoreLookupAt < storeLookupFailureCooldown {
            appendDebugLog(
                "Store-Lookup Cooldown uuid=\(storeLookupKey)",
                key: "store-lookup-cooldown-\(storeLookupKey)",
                minInterval: 5
            )
            return
        }

        pendingStoreLookupIdentityKey = storeLookupKey

        guard let url = storeLookupURL(for: beacon) else {
            pendingStoreLookupIdentityKey = nil
            appendDebugLog("Store-Lookup URL ungueltig uuid=\(storeLookupKey)")
            return
        }

        appendDebugLog("Store-Lookup startet rssi=\(rssi) url=\(url.absoluteString)")

        performRequest(url: url) { [weak self] result in
            guard let self else { return }

            defer {
                DispatchQueue.main.async {
                    if self.pendingStoreLookupIdentityKey == storeLookupKey {
                        self.pendingStoreLookupIdentityKey = nil
                    }
                }
            }

            switch result {
            case .failure(let error):
                if case LayoutLoadingError.httpStatus(404) = error {
                    self.appendDebugLog("Store-Lookup HTTP 404")
                    DispatchQueue.main.async {
                        self.lastFailedStoreLookupIdentityKey = storeLookupKey
                        self.lastFailedStoreLookupAt = Date().timeIntervalSince1970
                        self.clearDetectedStore()
                        if self.selectedLayoutMode == .currentServer {
                            self.loadDefaultCurrentServerLayout()
                        }
                    }
                    return
                }
                AppLog.network.error("Store-Detection fehlgeschlagen: \(error.localizedDescription, privacy: .private)")
                self.appendDebugLog("Store-Lookup Fehler: \(error.localizedDescription)")
            case .success(let data):
                self.appendDebugLog("Store-Lookup bytes=\(data.count) body=\(self.bodyPreview(data))")
                do {
                    let detection = try JSONDecoder.indooro.decode(StoreByBeaconResponse.self, from: data)
                    self.appendDebugLog(
                        "Store-Lookup decodiert store=\(detection.store.name) id=\(detection.store.id.uuidString)"
                    )
                    DispatchQueue.main.async {
                        self.applyDetectedStore(detection, identityKey: storeLookupKey)
                    }
                } catch {
                    AppLog.network.error("Store-Detection konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                    self.appendDebugLog("Store-Lookup Decode-Fehler: \(error.localizedDescription)")
                }
            }
        }
    }

    @Published var suggestedPilotStore: MobileStoreSummary?

    func openSuggestedPilotStore(_ store: MobileStoreSummary) {
        suggestedPilotStore = nil
        detectedStore = store
        loadStoreLayout(storeId: store.id)
    }

    private func applyDetectedStore(_ detection: StoreByBeaconResponse, identityKey: String) {
        if !AppEnvironment.allowsExtendedFeatures {
            if activeLayoutStore == nil && detectedStore == nil { suggestedPilotStore = detection.store }
            return
        }
        let hasAppliedStoreLayout = activeLayoutStore?.id == detection.store.id
        let shouldLoadStoreLayout = !hasAppliedStoreLayout || selectedLayoutMode != .currentServer

        appendDebugLog(
            "Store erkannt \(detection.store.name), selectedMode=\(selectedLayoutMode.rawValue), loadLayout=\(shouldLoadStoreLayout)"
        )
        detectedStore = detection.store
        activeStoreBeaconIdentityKey = identityKey
        lastFailedStoreLookupIdentityKey = nil
        lastFailedStoreLookupAt = nil

        guard shouldLoadStoreLayout else {
            return
        }

        loadStoreLayout(for: detection.store, identityKey: identityKey, source: .beacon)
    }

    private func clearDetectedStore() {
        detectedStore = nil
        activeStoreBeaconIdentityKey = nil
    }

    // MARK: - Layout/pipeline bootstrap

    private func restorePersistedLayoutSelection() {
        let defaults = UserDefaults.standard
        if let rawMode = defaults.string(forKey: selectedLayoutModeDefaultsKey),
           let persistedMode = LayoutSelectionMode(rawValue: rawMode) {
            selectedLayoutMode = persistedMode
        } else {
            selectedLayoutMode = .currentServer
        }

        selectedLayoutId = defaults.string(forKey: selectedLayoutIdDefaultsKey)

        if selectedLayoutMode == .version,
           let selectedLayoutId,
           !selectedLayoutId.isEmpty {
            selectedLayoutName = layoutHistory.first(where: { $0.layoutId == selectedLayoutId })?.displayName
                ?? "Version \(selectedLayoutId.prefix(8))"
            loadLayoutVersion(withId: selectedLayoutId)
        } else {
            selectedLayoutMode = .currentServer
            selectedLayoutId = nil
            selectedLayoutName = "Aktuelles Server-Layout"
            loadCurrentServerLayout()
        }
    }

    private func persistLayoutSelection() {
        let defaults = UserDefaults.standard
        defaults.set(selectedLayoutMode.rawValue, forKey: selectedLayoutModeDefaultsKey)
        defaults.set(selectedLayoutId, forKey: selectedLayoutIdDefaultsKey)
    }

    private func refreshSelectedLayoutPresentationIfNeeded() {
        guard selectedLayoutMode == .version,
              let selectedLayoutId,
              let version = layoutHistory.first(where: { $0.layoutId == selectedLayoutId }) else {
            return
        }

        selectedLayoutName = version.displayName
    }

    private func loadCurrentServerLayout() {
        if let detectedStore {
            loadStoreLayout(for: detectedStore, identityKey: activeStoreBeaconIdentityKey, source: .beacon)
            return
        }

        loadDefaultCurrentServerLayout()
    }

    private func loadDefaultCurrentServerLayout() {
        guard let url = currentLayoutURL() else {
            loadBundleLayoutFallback(reason: "Server-URL ungueltig")
            return
        }

        appendDebugLog("Default-Layout Request url=\(url.absoluteString)")
        let loadGeneration = beginLayoutLoad()
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isCurrentLayoutLoad(loadGeneration) else {
                    self.appendDebugLog("Default-Layout Antwort ignoriert: veraltete Generation")
                    return
                }

                switch result {
                case .success(let data):
                    do {
                        let layout = try self.decodeLayout(from: data)
                        self.applyLayout(layout)
                        self.activeLayoutStore = nil
                        self.activeLayoutStoreSource = nil
                        self.clearStoreLayoutFailureMessageIfNeeded()
                        self.selectedLayoutMode = .currentServer
                        self.selectedLayoutId = nil
                        self.selectedLayoutName = "Aktuelles Server-Layout"
                        self.activeLayoutDescription = self.currentLayoutDescription(for: layout)
                        self.isLoadingLayout = false
                        self.persistLayoutSelection()
                        self.layoutCache.save(data, storeID: nil)
                        self.appendDebugLog("Default-Layout angewendet shop=\(layout.shopName)")
                    } catch {
                        AppLog.network.error("Aktuelles Server-Layout konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                        self.appendDebugLog("Default-Layout Decode-Fehler: \(error.localizedDescription)")
                        self.loadOfflineFallbackAfterDefaultLayoutFailure(reason: "Server-Layout nicht lesbar")
                    }
                case .failure(let error):
                    AppLog.network.error("Aktuelles Server-Layout konnte nicht geladen werden: \(error.localizedDescription, privacy: .private)")
                    self.appendDebugLog("Default-Layout Fehler: \(error.localizedDescription)")
                    self.loadOfflineFallbackAfterDefaultLayoutFailure(reason: "Server momentan nicht erreichbar")
                }
            }
        }
    }

    private func loadStoreLayout(
        for store: MobileStoreSummary,
        identityKey: String? = nil,
        source: StoreLayoutActivationSource
    ) {
        guard let url = detectedStoreLayoutURL(storeID: store.id) else {
            loadBundleLayoutFallback(reason: "Store-Layout-URL ungueltig")
            return
        }

        appendDebugLog("Store-Layout Request store=\(store.name) url=\(url.absoluteString)")
        let loadGeneration = beginLayoutLoad()
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isCurrentLayoutLoad(loadGeneration) else {
                    self.appendDebugLog("Store-Layout Antwort ignoriert: veraltete Generation")
                    return
                }

                switch result {
                case .success(let data):
                    do {
                        let (layout, isFallback) = try self.decodeMobileLayout(from: data)
                        self.applyLayout(layout)
                        self.activeLayoutStore = store
                        self.activeLayoutStoreSource = source
                        self.clearStoreLayoutFailureMessageIfNeeded()
                        self.selectedLayoutMode = .currentServer
                        self.selectedLayoutId = nil
                        self.selectedLayoutName = store.name
                        self.appliedLayoutIsFallback = isFallback
                        self.activeLayoutDescription = StoreLayoutDescription.storeLayout(
                            storeName: store.name,
                            fallback: isFallback,
                            regularDescription: self.currentStoreLayoutDescription(for: layout, store: store)
                        )
                        self.isLoadingLayout = false
                        self.persistLayoutSelection()
                        self.layoutCache.save(data, storeID: store.id.uuidString)
                        self.rememberLastSelectedStore(store)
                        self.appendDebugLog(
                            "Store-Layout angewendet shop=\(layout.shopName) grid=\(layout.gridSize.width)x\(layout.gridSize.height) elements=\(layout.elements.count) beacons=\(layout.elements.filter { $0.type == "beacon" }.count)"
                        )
                    } catch {
                        AppLog.network.error("Store-Layout konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                        self.appendDebugLog("Store-Layout Decode-Fehler: \(error.localizedDescription)")
                        if !self.applyOfflineStoreLayoutIfAvailable(store: store, source: source) {
                            self.markDetectedStoreLayoutFailed(
                                store: store,
                                identityKey: identityKey,
                                reason: "Store-Layout nicht lesbar"
                            )
                        }
                    }
                case .failure(let error):
                    AppLog.network.error("Store-Layout konnte nicht geladen werden: \(error.localizedDescription, privacy: .private)")
                    self.appendDebugLog("Store-Layout Fehler: \(error.localizedDescription)")
                    if !self.applyOfflineStoreLayoutIfAvailable(store: store, source: source) {
                        self.markDetectedStoreLayoutFailed(
                            store: store,
                            identityKey: identityKey,
                            reason: error.localizedDescription
                        )
                    }
                }
            }
        }
    }

    /// Store-Layout fehlgeschlagen: vorhandene, decodierbare Offline-Kopie dieses Stores anwenden.
    /// Liefert `false`, wenn keine nutzbare Kopie existiert (dann bleibt das Fehlerverhalten).
    private func applyOfflineStoreLayoutIfAvailable(
        store: MobileStoreSummary,
        source: StoreLayoutActivationSource
    ) -> Bool {
        guard let cached = layoutCache.load(storeID: store.id.uuidString) else {
            return false
        }
        return applyOfflineStoreLayout(
            data: cached.data,
            savedAt: cached.savedAt,
            store: store,
            source: source
        )
    }

    /// Offline-Kopie eines Stores anwenden; wie der Erfolgsfall, nur mit Offline-Beschreibung.
    private func applyOfflineStoreLayout(
        data: Data,
        savedAt: Date,
        store: MobileStoreSummary,
        source: StoreLayoutActivationSource
    ) -> Bool {
        guard let decoded = try? decodeMobileLayout(from: data) else {
            appendDebugLog("Store-Offline-Kopie nicht lesbar store=\(store.name)")
            return false
        }

        applyLayout(decoded.layout)
        activeLayoutStore = store
        activeLayoutStoreSource = source
        clearStoreLayoutFailureMessageIfNeeded()
        selectedLayoutMode = .currentServer
        selectedLayoutId = nil
        selectedLayoutName = store.name
        appliedLayoutIsFallback = true
        activeLayoutDescription = "\(store.name) • Offline-Kopie vom \(offlineCopyDate(savedAt))"
        isLoadingLayout = false
        persistLayoutSelection()
        appendDebugLog("Store-Layout aus Offline-Kopie angewendet store=\(store.name)")
        return true
    }

    /// Default-Layout fehlgeschlagen (6.4): Cache des zuletzt gewaehlten Stores -> `default.json`
    /// -> History-Fallback -> Bundle-Layout (letzter Ausweg).
    private func loadOfflineFallbackAfterDefaultLayoutFailure(reason: String) {
        if let lastStore = lastSelectedStoreFromDefaults(),
           applyOfflineStoreLayoutIfAvailable(store: lastStore, source: .manual) {
            return
        }

        if let cached = layoutCache.load(storeID: nil),
           applyOfflineDefaultLayout(data: cached.data, savedAt: cached.savedAt) {
            return
        }

        loadLatestHistoryVersionFallback(reason: reason)
    }

    private func applyOfflineDefaultLayout(data: Data, savedAt: Date) -> Bool {
        guard let layout = try? decodeLayout(from: data) else {
            appendDebugLog("Default-Offline-Kopie nicht lesbar")
            return false
        }

        applyLayout(layout)
        activeLayoutStore = nil
        activeLayoutStoreSource = nil
        clearStoreLayoutFailureMessageIfNeeded()
        selectedLayoutMode = .currentServer
        selectedLayoutId = nil
        selectedLayoutName = "Aktuelles Server-Layout"
        appliedLayoutIsFallback = true
        activeLayoutDescription = "\(layout.shopName) • Offline-Kopie vom \(offlineCopyDate(savedAt))"
        isLoadingLayout = false
        persistLayoutSelection()
        appendDebugLog("Default-Layout aus Offline-Kopie angewendet shop=\(layout.shopName)")
        return true
    }

    private func rememberLastSelectedStore(_ store: MobileStoreSummary) {
        let defaults = UserDefaults.standard
        defaults.set(store.id.uuidString, forKey: lastSelectedStoreIDDefaultsKey)
        if let summaryData = try? JSONEncoder().encode(PersistedStoreSummary(store)) {
            defaults.set(summaryData, forKey: lastSelectedStoreSummaryDefaultsKey)
        }
    }

    private func lastSelectedStoreFromDefaults() -> MobileStoreSummary? {
        let defaults = UserDefaults.standard
        guard let storeIDString = defaults.string(forKey: lastSelectedStoreIDDefaultsKey),
              let summaryData = defaults.data(forKey: lastSelectedStoreSummaryDefaultsKey),
              let summary = try? JSONDecoder().decode(PersistedStoreSummary.self, from: summaryData),
              summary.id.uuidString == storeIDString else {
            return nil
        }
        return summary.store
    }

    private func offlineCopyDate(_ date: Date) -> String {
        BeaconManager.offlineCopyDateFormatter.string(from: date)
    }

    private func loadLayoutVersion(withId layoutId: String) {
        guard let url = layoutVersionURL(layoutId: layoutId) else {
            fallbackFromMissingVersion(withMessage: "Versions-URL ungueltig")
            return
        }

        let loadGeneration = beginLayoutLoad()
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isCurrentLayoutLoad(loadGeneration) else { return }

                switch result {
                case .success(let data):
                    do {
                        let layout = try self.decodeLayout(from: data)
                        self.applyLayout(layout)
                        self.activeLayoutStore = nil
                        self.activeLayoutStoreSource = nil
                        self.clearStoreLayoutFailureMessageIfNeeded()
                        self.selectedLayoutMode = .version
                        self.selectedLayoutId = layoutId
                        self.selectedLayoutName = self.layoutHistory.first(where: { $0.layoutId == layoutId })?.displayName
                            ?? self.fallbackVersionName(for: layout, layoutId: layoutId)
                        self.activeLayoutDescription = self.versionLayoutDescription(for: layout, layoutId: layoutId)
                        self.isLoadingLayout = false
                        self.persistLayoutSelection()
                    } catch {
                        AppLog.network.error("Layout-Version konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                        self.fallbackFromMissingVersion(withMessage: "Version nicht mehr lesbar")
                    }
                case .failure(let error):
                    AppLog.network.error("Layout-Version konnte nicht geladen werden: \(error.localizedDescription, privacy: .private)")
                    self.fallbackFromMissingVersion(withMessage: "Version nicht mehr verfuegbar")
                }
            }
        }
    }

    private func fallbackFromMissingVersion(withMessage message: String) {
        selectedLayoutMode = .currentServer
        selectedLayoutId = nil
        selectedLayoutName = "Aktuelles Server-Layout"
        persistLayoutSelection()
        loadCurrentServerLayout()

        if activeLayoutDescription.contains("Bundle-Layout") {
            activeLayoutDescription = bundleLayoutDescription(reason: message)
        }
    }

    private func loadBundleLayoutFallback(reason: String? = nil) {
        _ = beginLayoutLoad()
        guard let layout = loadLayoutFromJSON() else {
            isLoadingLayout = false
            activeLayoutDescription = "Kein Bundle-Layout verfuegbar"
            return
        }

        applyLayout(layout)
        activeLayoutStore = nil
        activeLayoutStoreSource = nil
        clearStoreLayoutFailureMessageIfNeeded()
        activeLayoutDescription = bundleLayoutDescription(reason: reason)
        isLoadingLayout = false
    }

    private func loadLatestHistoryVersionFallback(reason: String) {
        guard let url = layoutHistoryURL(limit: 1) else {
            loadBundleLayoutFallback(reason: reason)
            return
        }

        let loadGeneration = beginLayoutLoad()
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isCurrentLayoutLoad(loadGeneration) else { return }

                switch result {
                case .success(let data):
                    do {
                        let history = try self.decodeLayoutHistory(from: data)
                        if let latestVersion = history.first {
                            self.layoutHistory = self.mergeLayoutHistory(history)
                            self.loadLatestVersionAsCurrentFallback(version: latestVersion)
                        } else {
                            self.loadBundleLayoutFallback(reason: reason)
                        }
                    } catch {
                        AppLog.network.error("Letzte Layout-Version konnte nicht als Fallback decodiert werden: \(error.localizedDescription, privacy: .private)")
                        self.loadBundleLayoutFallback(reason: reason)
                    }
                case .failure(let error):
                    AppLog.network.error("Letzte Layout-Version konnte nicht als Fallback geladen werden: \(error.localizedDescription, privacy: .private)")
                    self.loadBundleLayoutFallback(reason: reason)
                }
            }
        }
    }

    @discardableResult
    private func loadLayoutFromJSON() -> LayoutData? {
        guard let url = Bundle.main.url(forResource: "layout", withExtension: "json") else {
            return nil
        }

        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(LayoutData.self, from: data)
        } catch {
            AppLog.network.error("JSON Fehler beim Bundle-Layout: \(error, privacy: .private)")
            return nil
        }
    }

    private func applyLayout(_ layout: LayoutData) {
        appliedLayoutIsFallback = false
        gridWidth = layout.gridSize.width
        gridHeight = layout.gridSize.height
        shelves = layout.elements.filter { $0.type != "beacon" }
        beacons = buildBeacons(from: layout.elements)
        appendDebugLog(
            "applyLayout shop=\(layout.shopName) grid=\(gridWidth)x\(gridHeight) shelves=\(shelves.count) beacons=\(beacons.count)"
        )
        unmatchedBeaconCounts.removeAll()
        clearBeaconMeasurements()
        rebuildNavigationPipeline()
        layoutRevision += 1
        #if DEBUG
        NavigationRecorder.shared.recordLayout(
            id: layout.layoutId, revision: layoutRevision, shopName: layout.shopName
        )
        #endif
        shadowPositioning?.setLayout(layout, revision: layoutRevision)
        setFixedTargetIfNeeded()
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

    private func mergeLayoutHistory(_ incomingHistory: [LayoutVersionSummary]) -> [LayoutVersionSummary] {
        var merged = incomingHistory
        for version in layoutHistory where !merged.contains(where: { $0.layoutId == version.layoutId }) {
            merged.append(version)
        }
        return merged
    }

    private func loadLatestVersionAsCurrentFallback(version: LayoutVersionSummary) {
        guard let url = layoutVersionURL(layoutId: version.layoutId) else {
            loadBundleLayoutFallback(reason: "Fallback-Version nicht lesbar")
            return
        }

        let loadGeneration = beginLayoutLoad()
        performRequest(url: url) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                guard self.isCurrentLayoutLoad(loadGeneration) else { return }

                switch result {
                case .success(let data):
                    do {
                        let layout = try self.decodeLayout(from: data)
                        self.applyLayout(layout)
                        self.activeLayoutStore = nil
                        self.activeLayoutStoreSource = nil
                        self.clearStoreLayoutFailureMessageIfNeeded()
                        self.selectedLayoutMode = .currentServer
                        self.selectedLayoutId = nil
                        self.selectedLayoutName = "Aktuelles Server-Layout"
                        self.activeLayoutDescription = self.currentLayoutFallbackDescription(for: layout)
                        self.isLoadingLayout = false
                        self.persistLayoutSelection()
                    } catch {
                        AppLog.network.error("Fallback-Version konnte nicht decodiert werden: \(error.localizedDescription, privacy: .private)")
                        self.loadBundleLayoutFallback(reason: "Fallback-Version nicht lesbar")
                    }
                case .failure(let error):
                    AppLog.network.error("Fallback-Version konnte nicht geladen werden: \(error.localizedDescription, privacy: .private)")
                    self.loadBundleLayoutFallback(reason: "Fallback-Version nicht verfuegbar")
                }
            }
        }
    }

    private func beginLayoutLoad() -> Int {
        layoutLoadGeneration += 1
        isLoadingLayout = true
        return layoutLoadGeneration
    }

    private func isCurrentLayoutLoad(_ generation: Int) -> Bool {
        generation == layoutLoadGeneration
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

        guard let url = storeDetectionBeaconIdentitiesURL() else {
            return
        }

        isLoadingStoreDetectionBeacons = true
        lastStoreDetectionBeaconRefreshAt = now
        appendDebugLog("Store-Beacon-Identities Request url=\(url.absoluteString)")

        performRequest(url: url) { [weak self] result in
            guard let self else { return }

            let data: Data
            switch result {
            case .failure(let error):
                DispatchQueue.main.async {
                    self.isLoadingStoreDetectionBeacons = false
                }
                self.appendDebugLog("Store-Beacon-Identities Fehler: \(error.localizedDescription)")
                return
            case .success(let body):
                data = body
            }

            do {
                let catalog = try JSONDecoder.indooro.decode(StoreDetectionBeaconCatalog.self, from: data)
                let uuids = Set(catalog.uuidStrings.compactMap { BeaconUUIDNormalizer.uuid(from: $0) })
                DispatchQueue.main.async {
                    self.isLoadingStoreDetectionBeacons = false
                    guard !uuids.isEmpty else {
                        self.appendDebugLog("Store-Beacon-Identities leer")
                        return
                    }

                    if uuids != self.storeDetectionIBeaconUUIDs {
                        self.storeDetectionIBeaconUUIDs = uuids
                        self.rangingConstraints = self.buildRangingConstraints()
                        self.configureBeaconScanningForCurrentMode()
                    }
                    self.appendDebugLog("Store-Beacon-Identities geladen count=\(uuids.count)")
                }
            } catch {
                DispatchQueue.main.async {
                    self.isLoadingStoreDetectionBeacons = false
                }
                self.appendDebugLog("Store-Beacon-Identities Decode-Fehler: \(error.localizedDescription)")
            }
        }
    }

    private func markDetectedStoreLayoutFailed(
        store: MobileStoreSummary,
        identityKey: String?,
        reason: String
    ) {
        isLoadingLayout = false
        activeStoreBeaconIdentityKey = nil
        activeLayoutStore = nil
        activeLayoutStoreSource = nil
        navigationTargetRequests.send(.clear)
        activeLayoutDescription = "\(store.name) erkannt • Layout nicht geladen: \(reason)"
        navigationStatusMessage = storeLayoutFailureStatusMessage

        if let identityKey {
            lastFailedStoreLookupIdentityKey = identityKey
            lastFailedStoreLookupAt = Date().timeIntervalSince1970
        }
    }

    private func clearStoreLayoutFailureMessageIfNeeded() {
        if navigationStatusMessage == storeLayoutFailureStatusMessage {
            navigationStatusMessage = nil
        }
    }

    private func performRequest(url: URL, completion: @escaping (Result<Data, Error>) -> Void) {
        guard let endpoint = LegacyGETEndpoint(url: url) else {
            appendDebugLog("HTTP ungueltige URL \(url.path)")
            completion(.failure(LayoutLoadingError.invalidResponse))
            return
        }
        let client = apiClient
        Task { [weak self] in
            let result = await client.sendResult(endpoint)
            guard let self else { return }
            switch result {
            case .failure(let error):
                self.appendDebugLog("HTTP Fehler \(url.path): \(error)")
                completion(.failure(Self.legacyError(from: error)))
            case .success(let raw):
                self.appendDebugLog(
                    "HTTP 200 \(url.path) bytes=\(raw.data.count)",
                    key: "http-success-\(url.path)",
                    minInterval: 1
                )
                completion(.success(raw.data))
            }
        }
    }

    /// Bildet `APIError` auf die Fehler ab, die die Aufrufer bisher von `URLSession` bekamen.
    nonisolated private static func legacyError(from error: APIError) -> Error {
        switch error {
        case .offline: URLError(.notConnectedToInternet)
        case .transport(let code): URLError(code)
        case .cancelled: URLError(.cancelled)
        case .http(let status, _): LayoutLoadingError.httpStatus(status)
        case .decoding: LayoutLoadingError.invalidResponse
        }
    }

    private func decodeLayout(from data: Data) throws -> LayoutData {
        let decoder = JSONDecoder.indooro

        if let layout = try? decoder.decode(LayoutData.self, from: data) {
            return layout
        }

        if let envelope = try? decoder.decode(LayoutEnvelope.self, from: data),
           let layout = envelope.layout ?? envelope.data ?? envelope.current ?? envelope.version {
            return layout
        }

        throw LayoutLoadingError.decodingFailed
    }

    /// Layout samt `fallback`-Flag aus `GET /mobile/stores/{id}/layout/current`; Roh-Layouts ohne Flag gelten als nicht fallback.
    private func decodeMobileLayout(from data: Data) throws -> (layout: LayoutData, isFallback: Bool) {
        let decoder = JSONDecoder.indooro

        if let response = try? decoder.decode(MobileLayoutResponse.self, from: data) {
            return (response.layout, response.fallback == true)
        }

        return (try decodeLayout(from: data), false)
    }

    private func decodeMobileStores(from data: Data) throws -> [MobileStoreSummary] {
        let decoder = JSONDecoder.indooro

        if let stores = try? decoder.decode([MobileStoreSummary].self, from: data) {
            return stores
        }

        if let envelope = try? decoder.decode(MobileStoresEnvelope.self, from: data) {
            return envelope.stores ?? envelope.items ?? envelope.data ?? []
        }

        throw LayoutLoadingError.decodingFailed
    }

    private func decodeLayoutHistory(from data: Data) throws -> [LayoutVersionSummary] {
        let decoder = JSONDecoder.indooro

        if let history = try? decoder.decode([LayoutVersionSummary].self, from: data) {
            return history
        }

        if let envelope = try? decoder.decode(LayoutHistoryEnvelope.self, from: data) {
            return envelope.versions ?? envelope.history ?? envelope.items ?? envelope.data ?? []
        }

        throw LayoutLoadingError.decodingFailed
    }

    private func currentLayoutURL() -> URL? {
        URL(string: "\(apiBase)/layout/current")
    }

    private func mobileStoresURL() -> URL? {
        URL(string: "\(apiBase)/mobile/stores")
    }

    private func storeDetectionBeaconIdentitiesURL() -> URL? {
        URL(string: "\(apiBase)/mobile/stores/beacon-identities")
    }

    private func detectedStoreLayoutURL(storeID: UUID) -> URL? {
        URL(string: "\(apiBase)/mobile/stores/\(storeID.uuidString.lowercased())/layout/current")
    }

    private func layoutHistoryURL(limit: Int) -> URL? {
        guard var components = URLComponents(string: "\(apiBase)/layout/history") else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "limit", value: String(limit))]
        return components.url
    }

    private func layoutVersionURL(layoutId: String) -> URL? {
        let encodedLayoutId = layoutId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? layoutId
        return URL(string: "\(apiBase)/layout/versions/\(encodedLayoutId)")
    }

    private func currentLayoutDescription(for layout: LayoutData) -> String {
        var parts = [layout.shopName, "Live aus LeoCloud"]
        if let timestamp = LayoutTimestampFormatter.display(layout.savedAt ?? layout.exportDate) {
            parts.append(timestamp)
        }
        return parts.joined(separator: " • ")
    }

    private func currentStoreLayoutDescription(for layout: LayoutData, store: MobileStoreSummary) -> String {
        var parts = [store.name, "Aktive Filiale"]
        if let timestamp = LayoutTimestampFormatter.display(layout.savedAt ?? layout.exportDate) {
            parts.append(timestamp)
        }
        return parts.joined(separator: " • ")
    }

    private func currentLayoutFallbackDescription(for layout: LayoutData) -> String {
        var parts = [layout.shopName, "Fallback auf letzte Version"]
        if let timestamp = LayoutTimestampFormatter.display(layout.savedAt ?? layout.exportDate) {
            parts.append(timestamp)
        }
        return parts.joined(separator: " • ")
    }

    private func versionLayoutDescription(for layout: LayoutData, layoutId: String) -> String {
        var parts = [layout.shopName, "Gespeicherte Version"]
        if let timestamp = LayoutTimestampFormatter.display(layout.savedAt ?? layout.exportDate) {
            parts.append(timestamp)
        } else {
            parts.append("ID \(layoutId.prefix(8))")
        }
        return parts.joined(separator: " • ")
    }

    private func fallbackVersionName(for layout: LayoutData, layoutId: String) -> String {
        if let timestamp = LayoutTimestampFormatter.display(layout.savedAt ?? layout.exportDate) {
            return "Version vom \(timestamp)"
        }
        return "Version \(layoutId.prefix(8))"
    }

    private func bundleLayoutDescription(reason: String?) -> String {
        if let reason, !reason.isEmpty {
            return "Bundle-Layout aktiv • \(reason)"
        }
        return "Bundle-Layout aktiv"
    }

    private func rebuildNavigationPipeline() {
        // `layoutRevision` wird erst nach dem Neubau erhoeht; der Snapshot traegt die neue Revision.
        let snapshot = LayoutGraphSnapshot(
            revision: layoutRevision + 1,
            gridWidth: Int(gridWidth),
            gridHeight: Int(gridHeight),
            elements: shelves
        )
        let graph = snapshot.graph

        navigationGraphSnapshot = snapshot
        #if DEBUG
        if let entrance = IndoorGraph.entrancePoint(in: shelves) {
            let unreachable = graph.unreachableShelves(in: shelves, from: entrance)
            if !unreachable.isEmpty {
                let described = unreachable.map { "\($0.id)(\($0.label ?? "-"))" }
                appendDebugLog("Unerreichbare Regale: \(described.joined(separator: ", "))")
            }
        }
        #endif
        updatePositioningStrategy(graph: graph)
        rangingConstraints = buildRangingConstraints()
    }

    /// Baut den Schaetzer beim ersten Layout ueber die Registry und konfiguriert ihn danach nur um: Messspeicher
    /// und Messungen bleiben erhalten (wie vorher der langlebige Speicher bei jedem Pipeline-Neubau).
    private func updatePositioningStrategy(graph: IndoorGraph) {
        let context = PositioningStrategyContext(
            beacons: beacons.map { (name: $0.name, point: SIMD2<Float>(Float($0.positionX), Float($0.positionY))) },
            graph: graph,
            bounds: mapBounds,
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
        guard let current = positioningStrategy, let graph = navigationGraph else { return }
        let wanted = AppEnvironment.positioningStrategyID
        guard wanted != current.id else { return }
        appendDebugLog("Positionierungsstrategie: \(current.id.rawValue) -> \(wanted.rawValue)")
        positioningStrategy = nil
        updatePositioningStrategy(graph: graph)
        #endif
    }

    private func setFixedTargetIfNeeded() {
        guard let fixedTargetCategory else { return }

        let shelf = shelves.first(where: { $0.category == fixedTargetCategory }) ?? shelves.first
        guard let shelf else { return }
        let tx = shelf.x + (shelf.width ?? 1) / 2
        let ty = shelf.y + (shelf.height ?? 1) / 2
        navigationTargetRequests.send(.set(SIMD2<Float>(Float(tx), Float(ty))))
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
            let storeBeacon = DetectedStoreBeacon(identity: parsed.identity)
            appendDebugLog(
                "iBeacon Manufacturer erkannt uuid=\(storeBeacon.uuidLookupKey) major=\(storeBeacon.major) minor=\(storeBeacon.minor) rssi=\(value) measuredPower=\(parsed.measuredPowerDBm.map(String.init) ?? "-")",
                key: "ibeacon-\(storeBeacon.uuidLookupKey)",
                minInterval: 2
            )
            handleDetectedStoreBeacon(storeBeacon, rssi: RSSI.intValue)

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
                major: storeBeacon.major,
                minor: storeBeacon.minor,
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

    private func storeLookupURL(for beacon: DetectedStoreBeacon) -> URL? {
        guard var components = URLComponents(string: "\(apiBase)/mobile/stores/by-beacon") else {
            return nil
        }

        components.queryItems = [
            URLQueryItem(name: "uuid", value: beacon.uuidLookupKey),
            URLQueryItem(name: "major", value: String(beacon.major)),
            URLQueryItem(name: "minor", value: String(beacon.minor))
        ]
        return components.url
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

private struct DetectedStoreBeacon {
    let uuid: UUID
    let major: Int
    let minor: Int

    init(rangedBeacon: CLBeacon) {
        uuid = rangedBeacon.uuid
        major = rangedBeacon.major.intValue
        minor = rangedBeacon.minor.intValue
    }

    init(identity: BeaconIdentity) {
        uuid = identity.uuid
        major = Int(identity.major)
        minor = Int(identity.minor)
    }

    var uuidLookupKey: String {
        uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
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
