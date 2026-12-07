import Foundation

public struct StabilizedNavigationConfig : Sendable {
    public var beacon = BeaconPositioningConfig()
    var poseFusion = PoseFusionConfig()
    public var route = RouteStabilityConfig()
    public var confidence = ConfidenceConfig()
    public var planning = PlanningConfig()
    var motion = MotionConfig()
    /// Optionaler Kartenabgleich (add-map-matching-to-walkable-graph); `enabled` ist standardmaessig aus.
    public var mapMatching = MapMatchingConfig()

    public static let `default` = StabilizedNavigationConfig()
}

// Bewegungsgestuetzte Schaetzung (improve-positioning-with-motion). Flag aus = Verhalten unveraendert.
// Alle Werte sind provisional bis zur Auswertung echter Aufnahmen (improve-positioning-with-motion Gruppe 4).
struct MotionConfig : Sendable {
    var motionAided: Bool = false // provisional (Flag, Default AUS)
    var standingAfterSeconds: TimeInterval = 1.5 // provisional
    var standingAlphaFactor: Float = 0.2 // provisional
    var stepLengthMeters: Float = 0.7 // provisional
    var headingToleranceRadians: Float = .pi / 3 // provisional
    var standingJumpConfirmations: Int = 12 // provisional
    // Kompasspeilung nur bei Genauigkeit bis dazu (wie reliableHeadingAccuracyThreshold) und nicht aelter als Sekunden.
    var headingMaxAccuracyDegrees: Double = 25 // provisional
    var headingMaxAgeSeconds: TimeInterval = 2.0 // provisional
}

public struct BeaconPositioningConfig : Sendable {
    public init() {}

    public var updateIntervalSeconds: TimeInterval = 0.35
    public var warmupSeconds: TimeInterval = 1.2
    var staleMeasurementSeconds: TimeInterval = 2.0
    /// Haltezeit der letzten Position ohne Loesung, danach `PositionDisplay.unknown`.
    public var positionHoldSeconds: TimeInterval = 6.0 // provisional
    var minBeaconCountForSolution: Int = 3
    var minDistanceMeters: Float = 0.35
    var maxDistanceMeters: Float = 11.0
    /// Distances within this margin of `minDistanceMeters`/`maxDistanceMeters` snap onto the bound, so the
    /// `<= maxDistanceMeters` selection does not depend on libm rounding (Glibc vs Darwin `pow`/`log10`).
    var distanceBoundEpsilonMeters: Float = 1e-6
    var pathLossExponent: Float = 2.8
    var defaultTxPowerDBm: Float = -72
    /// Time constant of the per-beacon distance filter (`BeaconFilterKind.timeConstant`).
    public var distanceFilterTimeConstantSeconds: TimeInterval = 2.0 // provisional
    /// Distance filter; `.kalman` is the legacy filter, kept for replay A/B comparison.
    public var filterKind: BeaconFilterKind = .timeConstant
    var solverResidualScaleMeters: Float = 0.85
    var solverDamping: Float = 0.55
}

struct PoseFusionConfig : Sendable {
    // Glaettung: estimate += alpha * (punkt - estimate), alpha linear nach Konfidenz.
    var estimatorHighConfidenceAlpha: Float = 0.46 // provisional
    var estimatorLowConfidenceAlpha: Float = 0.18 // provisional
    // Sprung-Gate: Punkt wird gehalten, wenn er weiter als
    // maxPlausibleSpeed * dt + jumpMargin vom Schaetzwert entfernt ist.
    var maxPlausibleSpeed: Float = 2.5 // provisional (m/s)
    var jumpMargin: Float = 0.85 // provisional (m)
    var jumpConfirmations: Int = 3 // provisional
    var jumpClusterRadius: Float = 1.275 // provisional (m)
}

public struct RouteStabilityConfig : Sendable {
    /// Abbiegestrafe der Routensuche in Metern pro Richtungswechsel.
    static let defaultTurnPenaltyMeters: Float = 1.5 // provisional

    var turnPenaltyMeters: Float = RouteStabilityConfig.defaultTurnPenaltyMeters // provisional
    // Fortschritt faellt nur, wenn die Projektion weiter als diese Toleranz hinter dem Maximum liegt.
    var progressBacktrackToleranceMeters: Float = 3.0 // provisional
    // Eine Off-Route-Evidenz gilt, solange die projizierte Position weiter als
    // offRouteDistanceMeters von der Route entfernt ist; nach offRouteHoldSeconds wird neu geroutet.
    var offRouteDistanceMeters: Float = 4.0 // provisional
    var offRouteHoldSeconds: TimeInterval = 2.5 // provisional
}

public struct ConfidenceConfig : Sendable {
    public var lowThreshold: Float = 0.35
    var recoverThreshold: Float = 0.55
    var minBeaconCountForTracking: Int = 3
}

public struct PlanningConfig : Sendable {
    // 2-opt auf dem offenen Pfad: ein Zug wird nur angewendet, wenn er mehr als dieses Minimum spart.
    var twoOptMinimumGainMeters: Float = 0.01 // provisional
    var twoOptMaxPasses: Int = 50 // provisional
}

extension StabilizedNavigationConfig {
    /// Motion model (steps and heading) switched on; default off. Public view of the internal motion settings.
    public var motionAided: Bool {
        get { motion.motionAided }
        set { motion.motionAided = newValue }
    }
}

/// Optionaler Kartenabgleich der projizierten Position (add-map-matching-to-walkable-graph D2).
/// Alle Zahlenwerte sind provisional bis zur Auswertung echter Aufnahmen; `enabled` ist standardmaessig aus.
public struct MapMatchingConfig : Sendable {
    public init() {}

    public var enabled = false // provisional (Flag, Default AUS)
    var candidateRadiusMeters: Float = 3.0 // provisional
    var observationSigmaMeters: Float = 1.5 // provisional
    var maxSpeedMetersPerSecond: Float = 2.5 // provisional (gleicher Wert wie PoseFusionConfig.maxPlausibleSpeed)
    var transitionMarginMeters: Float = 1.5 // provisional
    var switchMargin: Float = 2.0 // provisional (einheitenlose Kosten)
    var relocateConfirmations: Int = 3 // provisional
    var relocateClusterRadiusMeters: Float = 1.275 // provisional (gleicher Wert wie PoseFusionConfig.jumpClusterRadius)
}
