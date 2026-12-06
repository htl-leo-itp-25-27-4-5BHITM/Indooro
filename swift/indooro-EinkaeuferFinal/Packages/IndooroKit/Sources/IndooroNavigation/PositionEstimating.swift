import Foundation
import IndooroModels
#if canImport(CoreGraphics)
import CoreGraphics
#endif
#if canImport(simd)
import simd
#endif

/// Identifier of a positioning strategy (`trilateration`, ...). Unknown ids are representable on purpose:
/// validation happens in `PositioningStrategyRegistry.make`.
public struct PositioningStrategyID: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var description: String { rawValue }

    /// The current app pipeline (`PositioningPipeline`) and the default.
    public static let trilateration = PositioningStrategyID(rawValue: "trilateration")
    /// Reference strategy for benchmarks only (never selectable in the app).
    public static let weightedCentroid = PositioningStrategyID(rawValue: "weightedCentroid")
}

/// Result of one `estimate(at:)`. `trilateration` leaves `spreadMeters`, `aisleID` and `aisleProbability` nil.
public struct PositionEstimate: Equatable, Sendable {
    public var t: TimeInterval
    public var strategy: PositioningStrategyID
    /// Position that navigation consumes (on the walkable graph), or nil.
    public var point: SIMD2<Float>?
    /// Position before filtering, or nil.
    public var rawPoint: SIMD2<Float>?
    /// 0 to 1.
    public var confidence: Float
    public var spreadMeters: Float?
    public var aisleID: String?
    /// 0 to 1.
    public var aisleProbability: Float?
    /// Fresh measurements at estimate time.
    public var beaconsUsed: Int
    /// The jump gate held the previous position.
    public var wasHeld: Bool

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
        wasHeld: Bool = false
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
    }
}

/// Everything a strategy needs to know about the store: beacons, walkable graph, bounds and configuration.
public struct PositioningStrategyContext {
    public var beacons: [(name: String, point: SIMD2<Float>)]
    public var graph: IndoorGraph
    public var bounds: CGRect
    public var config: StabilizedNavigationConfig

    public init(
        beacons: [(name: String, point: SIMD2<Float>)],
        graph: IndoorGraph,
        bounds: CGRect,
        config: StabilizedNavigationConfig = .default
    ) {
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
            config: config
        )
    }
}

/// The seam between raw observations and a position. The app, the replay and the benchmark use positions only
/// through this protocol. Class-bound because strategies are stateful; used from one thread or actor at a time.
public protocol PositionEstimating: AnyObject {
    var id: PositioningStrategyID { get }
    func observe(_ observation: BeaconObservation)
    func observe(_ motion: MotionObservation)
    /// One estimate per tick; the tick schedule (app timer or replay clock) stays outside the strategy.
    func estimate(at time: TimeInterval) -> PositionEstimate
    /// Manual calibration to a map point; returns the effective (walkable) point.
    func calibrate(to point: SIMD2<Float>, at time: TimeInterval) -> SIMD2<Float>
    /// New graph, bounds, beacons and configuration (layout rebuild). Stored measurements are kept.
    func reconfigure(_ context: PositioningStrategyContext)
    /// Forgets samples, measurements and filter seeds.
    func reset()
    /// Diagnostic values for the debug beacon list; empty for strategies that do not provide them.
    func beaconReadings(at time: TimeInterval) -> [String: BeaconReading]
}

extension PositionEstimating {
    public func beaconReadings(at time: TimeInterval) -> [String: BeaconReading] { [:] }
}
