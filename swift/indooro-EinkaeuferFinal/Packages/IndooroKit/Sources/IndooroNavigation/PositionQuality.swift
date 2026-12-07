import Foundation
#if canImport(simd)
import simd
#endif

/// Wahrscheinlichkeit eines Gangs (Ids > 0; 0 = offene Flaeche und wird nie gefuehrt).
public struct AisleProbability: Equatable, Sendable {
    public var id: Int
    public var probability: Float

    public init(id: Int, probability: Float) {
        self.id = id
        self.probability = probability
    }
}

/// Qualitaet einer Schaetzung als Eingang der Navigation (use-aisle-confidence-in-navigation D1).
/// Felder wie `PositionEstimate` (EP-05): Strategie, Konfidenz, `spreadMeters`, Gang.
public struct NavigationEstimateQuality: Equatable, Sendable {
    public var strategyID: String
    /// Skala haengt von der Strategie ab.
    public var confidence: Float
    public var spreadRadiusMeters: Float
    /// Absteigend nach Wahrscheinlichkeit, bei Gleichstand die kleinere Id zuerst; `nil` = kein Posterior.
    public var aislePosterior: [AisleProbability]?

    public init(strategyID: String, confidence: Float, spreadRadiusMeters: Float, aislePosterior: [AisleProbability]? = nil) {
        self.strategyID = strategyID
        self.confidence = confidence
        self.spreadRadiusMeters = spreadRadiusMeters
        self.aislePosterior = aislePosterior
    }

    /// Wahrscheinlichkeit eines Gangs im Posterior (0, wenn er fehlt).
    public func probability(of aisle: Int) -> Float {
        aislePosterior?.first { $0.id == aisle }?.probability ?? 0
    }

    /// Baut die Qualitaet aus einer `PositionEstimate`. `trilateration` (und jede Strategie ohne eigenen Spread):
    /// Spread aus Solver-Residuum und Geometriewert, kein Posterior. `gridBayes`: Spread, Konfidenz und Gang
    /// unveraendert aus der Schaetzung. `nil`, wenn der Spread nicht bestimmbar ist (dann gilt der alte Pfad).
    public static func make(
        from estimate: PositionEstimate,
        config: NavigationQualityConfig = .default
    ) -> NavigationEstimateQuality? {
        let id = estimate.strategy.rawValue
        if id == NavigationQualityConfig.gridBayesID {
            guard let spread = estimate.spreadMeters else { return nil }
            var posterior: [AisleProbability]?
            if let raw = estimate.aisleID, let aisle = Int(raw), aisle > 0, let p = estimate.aisleProbability {
                posterior = [AisleProbability(id: aisle, probability: p)]
            }
            return NavigationEstimateQuality(
                strategyID: id, confidence: estimate.confidence, spreadRadiusMeters: spread, aislePosterior: posterior
            )
        }
        return make(
            strategyID: id,
            confidence: estimate.confidence,
            solverResidualMeters: estimate.solverResidualMeters,
            geometryScore: estimate.geometryScore,
            fallbackSpread: estimate.spreadMeters,
            config: config
        )
    }

    /// Trilateration-Abbildung (Spread aus Residuum und Geometrie); ohne beide Werte `fallbackSpread`, sonst `nil`.
    public static func make(
        strategyID: String,
        confidence: Float,
        solverResidualMeters: Float?,
        geometryScore: Float?,
        fallbackSpread: Float? = nil,
        config: NavigationQualityConfig = .default
    ) -> NavigationEstimateQuality? {
        let spread: Float
        if let residual = solverResidualMeters, let geometry = geometryScore {
            spread = config.trilaterationSpread(residualMeters: residual, geometryScore: geometry)
        } else if let fallbackSpread {
            spread = fallbackSpread
        } else {
            return nil
        }
        return NavigationEstimateQuality(strategyID: strategyID, confidence: confidence, spreadRadiusMeters: spread)
    }
}

public enum PositionQualityCause: Equatable, Sendable {
    case lowConfidence
    case wideSpread
}

/// Positionsqualitaet: `unknown`, `degraded(Ursache)`, `tracking`.
public enum PositionQualityState: Equatable, Sendable {
    case unknown
    case degraded(PositionQualityCause)
    case tracking
}

/// Zustandsautomat der Positionsqualitaet (reine Struktur, Zeit wird injiziert). Rein ueber den Aufrufer
/// gesteuert: Schaetzung (`update`), keine Loesung laenger als die Haltezeit (`markUnknown`), manuelle Position.
public struct PositionQualityMachine: Equatable, Sendable {
    public private(set) var state: PositionQualityState = .unknown
    private let config: NavigationQualityConfig
    private var spread: Float = 0
    private var recoverSince: TimeInterval?
    private var manualHold = false

    public init(config: NavigationQualityConfig = .default) {
        self.config = config
    }

    /// Halo-Radius: der Spread, begrenzt auf `haloMin...haloMax`, nur im Zustand `degraded`.
    public var haloRadiusMeters: Float? {
        guard case .degraded = state else { return nil }
        return max(config.haloMinRadiusMeters, min(config.haloMaxRadiusMeters, spread))
    }

    /// Eine Schaetzung mit Qualitaet. `unknown` -> erste Schaetzung ohne Haltezeit.
    public mutating func update(_ quality: NavigationEstimateQuality, at now: TimeInterval) {
        let thresholds = config.thresholds(for: quality.strategyID)
        spread = quality.spreadRadiusMeters
        let meetsExit = quality.confidence >= thresholds.confidenceExitDegraded
            && quality.spreadRadiusMeters <= thresholds.spreadExitDegraded

        if manualHold {
            // Manuelle Position gilt als tracking, bis die erste Schaetzung die Austrittsregel erfuellt.
            if meetsExit { manualHold = false }
            recoverSince = nil
            set(.tracking)
            return
        }

        switch state {
        case .unknown:
            recoverSince = nil
            set(meetsExit ? .tracking : .degraded(cause(quality, threshold: thresholds.confidenceExitDegraded)))
        case .tracking:
            if quality.confidence < thresholds.confidenceEnterDegraded {
                set(.degraded(.lowConfidence))
            } else if quality.spreadRadiusMeters > thresholds.spreadEnterDegraded {
                set(.degraded(.wideSpread))
            }
        case .degraded:
            if meetsExit {
                let since = recoverSince ?? now
                recoverSince = since
                if now - since >= config.qualityHoldSeconds {
                    recoverSince = nil
                    set(.tracking)
                }
            } else {
                recoverSince = nil
                set(.degraded(cause(quality, threshold: thresholds.confidenceExitDegraded)))
            }
        }
    }

    /// Die Pipeline meldet keine Position (`PositionDisplay.unknown`). Eine manuelle Position hat Vorrang.
    public mutating func markUnknown() {
        guard !manualHold else { return }
        recoverSince = nil
        set(.unknown)
    }

    /// Manuelle Position oder Ankerscan: tracking ohne Halo bis zur ersten Schaetzung, die den Austritt erfuellt.
    public mutating func manualPosition() {
        manualHold = true
        recoverSince = nil
        set(.tracking)
    }

    private func cause(_ quality: NavigationEstimateQuality, threshold: Float) -> PositionQualityCause {
        quality.confidence < threshold ? .lowConfidence : .wideSpread
    }

    private mutating func set(_ new: PositionQualityState) {
        state = new
    }
}
