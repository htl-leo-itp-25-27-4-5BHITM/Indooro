import Foundation

public struct StabilizedNavigationConfig : Sendable {
    public var beacon = BeaconPositioningConfig()
    var poseFusion = PoseFusionConfig()
    public var route = RouteStabilityConfig()
    public var confidence = ConfidenceConfig()
    public var planning = PlanningConfig()
    /// Positionsqualitaet und Gangvertrauen (use-aisle-confidence-in-navigation); alle Werte provisional.
    public var quality = NavigationQualityConfig()
    var motion = MotionConfig()
    /// Strategy the app and the replay use when nothing else is chosen. The default is `trilateration`; `gridBayes` is
    /// a candidate behind this flag (`add-grid-bayes-position-estimator`). Selection at run time:
    /// `PositioningStrategyID.resolve`.
    public var positioningStrategy: PositioningStrategyID = .trilateration
    /// Constants of the `gridBayes` strategy (all provisional).
    public var gridBayes = GridBayesConfig()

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

/// Schwellen der Positionsqualitaet je Strategie. Alle Werte sind provisional und nicht validiert.
public struct NavigationQualityThresholds: Equatable, Sendable {
    public var confidenceEnterDegraded: Float
    public var confidenceExitDegraded: Float
    public var spreadEnterDegraded: Float
    public var spreadExitDegraded: Float

    public init(confidenceEnterDegraded: Float, confidenceExitDegraded: Float, spreadEnterDegraded: Float, spreadExitDegraded: Float) {
        self.confidenceEnterDegraded = confidenceEnterDegraded
        self.confidenceExitDegraded = confidenceExitDegraded
        self.spreadEnterDegraded = spreadEnterDegraded
        self.spreadExitDegraded = spreadExitDegraded
    }
}

/// Alle Konstanten der Positionsqualitaet, des Gang-Trackers und der Gang-Evidenz fuer Off-Route
/// (Spec „Navigation quality parameters have documented defaults“). Jede Aenderung eines Werts braucht ein Delta
/// dieser Anforderung und einen Eintrag in `BASELINE.md`; kein Wert ist validiert.
public struct NavigationQualityConfig: Equatable, Sendable {
    public static let `default` = NavigationQualityConfig()
    /// Id der Strategie `gridBayes` (EP-06); hier nur als Zeichenkette, damit diese Aenderung ohne EP-06 baut.
    public static let gridBayesID = "gridBayes"

    /// Strategie `trilateration` (Konfidenz 0.35 / 0.55 wie `ConfidenceConfig`).
    public var trilateration = NavigationQualityThresholds(
        confidenceEnterDegraded: 0.35, // provisional
        confidenceExitDegraded: 0.55, // provisional
        spreadEnterDegraded: 5.0, // provisional
        spreadExitDegraded: 4.0 // provisional
    )
    /// Strategie `gridBayes` (Konfidenz ist Wahrscheinlichkeitsmasse innerhalb von 3 m).
    public var gridBayes = NavigationQualityThresholds(
        confidenceEnterDegraded: 0.50, // provisional
        confidenceExitDegraded: 0.70, // provisional
        spreadEnterDegraded: 4.0, // provisional
        spreadExitDegraded: 3.0 // provisional
    )
    public var qualityHoldSeconds: TimeInterval = 1.0 // provisional
    /// Schaltet Gang-Tracker, Off-Route-Gangbedingung und alles, was dem Posterior vertraut. Default AUS.
    public var aislePosteriorEnabled = false // provisional (Flag, Default AUS bis zur Kalibrierung)
    public var aisleSwitchEnterProbability: Float = 0.6 // provisional
    public var aisleSwitchMargin: Float = 0.2 // provisional
    public var aisleSwitchHoldSeconds: TimeInterval = 2.0 // provisional
    public var aisleLostProbability: Float = 0.15 // provisional
    public var offRouteAisleProbability: Float = 0.25 // provisional
    public var routeAisleLookaheadMeters: Float = 10.0 // provisional
    public var routeAisleSampleStepMeters: Float = 1.0 // provisional
    public var awayMotionSeconds: TimeInterval = 2.5 // provisional
    public var awayMotionMeters: Float = 2.0 // provisional
    public var aisleLockEscapeSeconds: TimeInterval = 5.0 // provisional
    public var aisleLockEscapeMeters: Float = 2.0 // provisional
    public var haloMinRadiusMeters: Float = 2.0 // provisional
    public var haloMaxRadiusMeters: Float = 10.0 // provisional
    /// Spread der Trilateration: floor + perResidual * residual + perGeometry * (1 - geometryScore); angenommene Form.
    public var trilaterationSpreadFloorMeters: Float = 1.5 // provisional
    public var trilaterationSpreadPerResidual: Float = 2.0 // provisional
    public var trilaterationSpreadPerGeometry: Float = 3.0 // provisional

    public init() {}

    /// Schwellen der Strategie; unbekannte Ids nutzen die Zeile `trilateration`.
    public func thresholds(for strategyID: String) -> NavigationQualityThresholds {
        strategyID == Self.gridBayesID ? gridBayes : trilateration
    }

    /// Spread der Trilateration in Metern aus Solver-Residuum und Geometriewert (0...1).
    public func trilaterationSpread(residualMeters: Float, geometryScore: Float) -> Float {
        trilaterationSpreadFloorMeters
            + trilaterationSpreadPerResidual * residualMeters
            + trilaterationSpreadPerGeometry * (1 - geometryScore)
    }
}
