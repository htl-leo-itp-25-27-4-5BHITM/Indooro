import Foundation

/// Gang-Tracker mit Hysterese (use-aisle-confidence-in-navigation D3). Reine Struktur, Zeit wird injiziert.
/// Verhalten nur, wenn der Aufrufer `aislePosteriorEnabled` beachtet und ein Posterior uebergibt.
public struct AisleTracker: Equatable, Sendable {
    public private(set) var currentAisleID: Int?
    /// Anzahl der Wechsel des aktuellen Gangs (Adoption aus `nil` zaehlt nicht als Wechsel).
    public private(set) var switchCount = 0
    private var candidateID: Int?
    private var candidateSince: TimeInterval?
    private var lostSince: TimeInterval?
    private let config: NavigationQualityConfig

    public init(config: NavigationQualityConfig = .default) {
        self.config = config
    }

    /// Ein Tick mit Posterior. `frozen` (Zustand degraded): kein Wechsel, kein Verlust.
    public mutating func update(posterior: [AisleProbability], at now: TimeInterval, frozen: Bool) {
        guard !frozen else { return }
        func p(_ id: Int) -> Float { posterior.first { $0.id == id }?.probability ?? 0 }

        // Kandidat: hoechste Wahrscheinlichkeit, Gleichstand kleinere Id, Id > 0.
        let candidate = posterior
            .filter { $0.id > 0 }
            .min { lhs, rhs in
                lhs.probability != rhs.probability ? lhs.probability > rhs.probability : lhs.id < rhs.id
            }

        guard let current = currentAisleID else {
            lostSince = nil
            candidateID = nil
            candidateSince = nil
            if let candidate, candidate.probability >= config.aisleSwitchEnterProbability {
                currentAisleID = candidate.id
            }
            return
        }

        // Wechsel: der Kandidat liegt ueber der Eintrittsschwelle und dem Abstand zum aktuellen Gang.
        if let candidate, candidate.id != current,
           candidate.probability >= config.aisleSwitchEnterProbability,
           candidate.probability - p(current) >= config.aisleSwitchMargin {
            if candidateID != candidate.id {
                candidateID = candidate.id
                candidateSince = now
            }
            if let since = candidateSince, now - since >= config.aisleSwitchHoldSeconds {
                currentAisleID = candidate.id
                switchCount += 1
                candidateID = nil
                candidateSince = nil
                lostSince = nil
                return
            }
        } else {
            candidateID = nil
            candidateSince = nil
        }

        // Verlust: der aktuelle Gang bleibt unter der Verlustschwelle (ein fertiger Wechsel hat Vorrang, s. oben).
        if p(current) < config.aisleLostProbability {
            let since = lostSince ?? now
            lostSince = since
            if now - since >= config.aisleSwitchHoldSeconds {
                currentAisleID = nil
                lostSince = nil
                candidateID = nil
                candidateSince = nil
            }
        } else {
            lostSince = nil
        }
    }

    /// Zustand unknown oder unmarkierter Kreuzungsbereich: Gang und anstehender Wechsel werden verworfen.
    public mutating func clear() {
        currentAisleID = nil
        candidateID = nil
        candidateSince = nil
        lostSince = nil
    }
}
