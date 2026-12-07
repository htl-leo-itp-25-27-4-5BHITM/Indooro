import Foundation
import IndooroModels
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

/// Identifier of a positioning strategy (`trilateration`, ...). Open set: new strategies add a static constant.
public struct PositioningStrategyID: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    /// The pipeline the app has always used (`PositioningPipeline`).
    public static let trilateration = PositioningStrategyID(rawValue: "trilateration")
    /// Reference strategy for benchmarks (never selectable in the app).
    public static let weightedCentroid = PositioningStrategyID(rawValue: "weightedCentroid")

    /// Environment variable that selects a strategy (DEBUG builds of the app, always in the command line tool).
    public static let environmentVariable = "INDOORO_POSITIONING_STRATEGY"
    /// Info.plist key of the app.
    public static let infoPlistKey = "IndooroPositioningStrategy"

    /// Resolution order: command line option, environment variable (only when `debug`), Info.plist value, default.
    /// Empty and whitespace-only values count as absent. The result is not validated against the registry.
    public static func resolve(
        option: String? = nil,
        environment: [String: String] = [:],
        infoValue: String? = nil,
        debug: Bool = true
    ) -> PositioningStrategyID {
        func clean(_ value: String?) -> String? {
            guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
            return trimmed
        }
        let candidates: [String?] = [option, debug ? environment[environmentVariable] : nil, infoValue]
        for candidate in candidates {
            if let value = clean(candidate) { return PositioningStrategyID(rawValue: value) }
        }
        return .trilateration
    }

    /// Resolution for the app: like `resolve`, then checked against the strategies the app may run. An unknown or
    /// reference-only value falls back to `trilateration`; `warning` is the one log line to write.
    public static func resolveForApp(
        option: String? = nil,
        environment: [String: String] = [:],
        infoValue: String? = nil,
        debug: Bool = true,
        registry: PositioningStrategyRegistryInstance = PositioningStrategyRegistry.shared
    ) -> (id: PositioningStrategyID, warning: String?) {
        let requested = resolve(option: option, environment: environment, infoValue: infoValue, debug: debug)
        if registry.appSelectableIDs.contains(requested) { return (requested, nil) }
        if registry.availableIDs.contains(requested) {
            return (.trilateration, "positioning strategy \(requested.rawValue) is reference-only, using trilateration")
        }
        return (.trilateration, "unknown positioning strategy \(requested.rawValue), using trilateration")
    }
}

/// Result of one `estimate(at:)`. `point` is what navigation consumes (on the walkable graph), `rawPoint` the
/// position before filtering. Strategies fill the optional uncertainty fields only when they have a model for them.
public struct PositionEstimate: Equatable, Sendable {
    public var t: TimeInterval
    public var strategy: PositioningStrategyID
    public var point: SIMD2<Float>?
    public var rawPoint: SIMD2<Float>?
    /// 0 to 1.
    public var confidence: Float
    public var spreadMeters: Float?
    public var aisleID: String?
    /// 0 to 1.
    public var aisleProbability: Float?
    public var beaconsUsed: Int
    public var wasHeld: Bool
    /// Display state (live, last known, unknown) when the strategy models it; `nil` = derive from `point`.
    public var display: PositionDisplay?
    /// Where the radio parameters of the strategy come from (grid Bayes: `assumedDefaults` until a store profile exists);
    /// `nil` for strategies without such parameters.
    public var parametersOrigin: ParametersOrigin?
    /// Solver residual and geometry score of the tick (trilateration only); input of the provisional spread
    /// mapping of `NavigationEstimateQuality.make` (use-aisle-confidence-in-navigation D1). `nil` = not modelled.
    public var solverResidualMeters: Float?
    public var geometryScore: Float?

    public init(
        t: TimeInterval,
        strategy: PositioningStrategyID,
        point: SIMD2<Float>? = nil,
        rawPoint: SIMD2<Float>? = nil,
        confidence: Float = 0,
        spreadMeters: Float? = nil,
        aisleID: String? = nil,
        aisleProbability: Float? = nil,
        beaconsUsed: Int = 0,
        wasHeld: Bool = false,
        display: PositionDisplay? = nil,
        parametersOrigin: ParametersOrigin? = nil,
        solverResidualMeters: Float? = nil,
        geometryScore: Float? = nil
    ) {
        self.t = t
        self.strategy = strategy
        self.point = point
        self.rawPoint = rawPoint
        self.confidence = confidence
        self.spreadMeters = spreadMeters
        self.aisleID = aisleID
        self.aisleProbability = aisleProbability
        self.beaconsUsed = beaconsUsed
        self.wasHeld = wasHeld
        self.display = display
        self.parametersOrigin = parametersOrigin
        self.solverResidualMeters = solverResidualMeters
        self.geometryScore = geometryScore
    }
}

/// Everything a strategy needs from the layout and the configuration.
public struct PositioningStrategyContext {
    public var beacons: [(name: String, point: SIMD2<Float>)]
    public var graph: IndoorGraph
    public var bounds: CGRect
    public var config: StabilizedNavigationConfig
    /// Reference RSSI at 1 m per beacon name from the layout or registry (`measuredPowerDbm`); empty = none.
    public var referenceRSSI: [String: Double]
    /// Layout elements (shelves, walls, ...) for strategies that model the line of sight (grid Bayes); empty = free floor.
    public var layoutElements: [LayoutElement]
    /// Store radio parameters of the grid Bayes strategy (documented assumed defaults until a store profile exists).
    public var radioProfile: StoreRadioProfile

    public init(
        beacons: [(name: String, point: SIMD2<Float>)],
        graph: IndoorGraph,
        bounds: CGRect,
        config: StabilizedNavigationConfig = .default,
        referenceRSSI: [String: Double] = [:],
        layoutElements: [LayoutElement] = [],
        radioProfile: StoreRadioProfile = .assumedDefaults
    ) {
        self.referenceRSSI = referenceRSSI
        self.layoutElements = layoutElements
        self.radioProfile = radioProfile
        self.beacons = beacons
        self.graph = graph
        self.bounds = bounds
        self.config = config
    }

    /// Context of a layout as `NavigationReplay` and the app build it.
    public init(layout: LayoutData, config: StabilizedNavigationConfig = .default) {
        self.init(
            beacons: NavigationReplay.layoutBeacons(layout),
            graph: NavigationReplay.makeGraph(layout),
            bounds: CGRect(x: 0, y: 0, width: layout.gridSize.width, height: layout.gridSize.height),
            config: config,
            referenceRSSI: NavigationReplay.layoutReferenceRSSI(layout),
            layoutElements: layout.elements
        )
    }
}

/// The seam between radio observations and a position. The app, the replay and the benchmark use positions only
/// through this protocol. Class-bound because strategies are stateful; used from one thread or actor at a time.
public protocol PositionEstimating: AnyObject {
    var id: PositioningStrategyID { get }
    func observe(_ observation: BeaconObservation)
    func observe(_ motion: MotionObservation)
    /// One estimate per tick; the tick scheduler (app timer, replay clock) lives outside the strategy.
    func estimate(at time: TimeInterval) -> PositionEstimate
    /// Manual calibration to a map point; returns the effective (projected) point.
    func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float>
    /// New graph, bounds, beacons or configuration (layout rebuild). Stored measurements stay, filter state restarts.
    func reconfigure(_ context: PositioningStrategyContext)
    /// Drops samples, measurements and the solver seed.
    func reset()
    /// Diagnostic: per-beacon values for the debug view.
    func beaconReadings(at time: TimeInterval) -> [String: BeaconReading]
}

extension PositionEstimating {
    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] { [:] }
}
