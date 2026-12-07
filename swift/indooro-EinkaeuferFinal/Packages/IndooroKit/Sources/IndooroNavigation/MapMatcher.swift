import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

/// Ergebnis eines Kartenabgleichs pro Aufruf (add-map-matching-to-walkable-graph D2).
public enum MapMatchStatus: Equatable, Sendable {
    /// Erreichbarer Punkt (oder erster Punkt nach Reset).
    case free
    /// Kein erreichbarer Kandidat: die vorige Position bleibt.
    case held
    /// Nach bestaetigten Stimmen auf einen nicht erreichbaren Punkt gesprungen.
    case relocated
}

/// Naht zwischen der gedaechtnislosen Projektion und dem Kartenabgleich (D1).
protocol WalkableProjecting {
    func project(_ point: SIMD2<Float>, at time: TimeInterval, spreadMeters: Float?) -> IndoorEdgeProjection?
    func reset(to projection: IndoorEdgeProjection?)
    /// Status des letzten Aufrufs; `nil` bei der gedaechtnislosen Projektion.
    var mapMatchStatus: MapMatchStatus? { get }
}

extension WalkableProjector: WalkableProjecting {
    func project(_ point: SIMD2<Float>, at time: TimeInterval, spreadMeters: Float?) -> IndoorEdgeProjection? {
        project(point)
    }

    func reset(to projection: IndoorEdgeProjection?) {}

    var mapMatchStatus: MapMatchStatus? { nil }
}

/// Projiziert eine Schaetzung auf den begehbaren Graphen mit Gedaechtnis: erreichbare Punkte innerhalb von
/// `maxSpeed * dt + margin` werden bevorzugt, ein klar besserer unerreichbarer Punkt braucht mehrere gleichlautende
/// Stimmen (D3, D4). Deterministisch, ohne Zufall und Wanduhr. Alle Zahlen stehen in `MapMatchingConfig`.
final class MapMatcher: WalkableProjecting {
    private let graph: IndoorGraph
    private let config: MapMatchingConfig

    private(set) var location: IndoorEdgeProjection?
    private var locationTime: TimeInterval?
    private var voteAnchor: SIMD2<Float>?
    private(set) var voteCount = 0
    private(set) var lastStatus: MapMatchStatus = .free

    /// Zwei Abstaende gelten als gleich, wenn sie sich hoechstens so weit unterscheiden (Meter).
    private static let tieTolerance: Float = 1e-5

    init(graph: IndoorGraph, config: MapMatchingConfig) {
        self.graph = graph
        self.config = config
    }

    var mapMatchStatus: MapMatchStatus? { lastStatus }

    func reset(to projection: IndoorEdgeProjection?) {
        location = projection
        locationTime = nil
        clearVotes()
    }

    func project(_ point: SIMD2<Float>, at time: TimeInterval, spreadMeters: Float?) -> IndoorEdgeProjection? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        guard let global = graph.nearestProjection(for: point) else { return nil }
        let spread = spreadMeters.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0

        guard let previous = location, graph.edge(id: previous.edgeID) != nil else {
            return accept(global, at: time, status: .free)
        }

        let elapsed = Float(max(0, time - (locationTime ?? time)))
        let allowance = config.maxSpeedMetersPerSecond * (elapsed.isFinite ? elapsed : 0) + config.transitionMarginMeters
        let reach = reachability(from: previous, allowance: allowance)

        if isReachable(global, reach: reach, allowance: allowance) {
            return accept(global, at: time, status: .free)
        }

        let radius = max(config.candidateRadiusMeters, spread)
        let sigma = max(config.observationSigmaMeters, spread)
        var best: IndoorEdgeProjection?
        for edge in graph.candidateEdges(near: point, within: radius).sorted(by: { $0.id < $1.id }) {
            guard let candidate = graph.project(point: point, onto: edge),
                  isReachable(candidate, reach: reach, allowance: allowance) else { continue }
            if let current = best {
                // Kandidaten laufen nach Kanten-ID aufsteigend: nur ein echt naeherer Punkt ersetzt den bisherigen.
                if candidate.distanceToPoint < current.distanceToPoint - Self.tieTolerance { best = candidate }
            } else {
                best = candidate
            }
        }

        let advantage: Float
        if let best {
            advantage = (best.distanceToPoint * best.distanceToPoint - global.distanceToPoint * global.distanceToPoint) / (sigma * sigma)
        } else {
            advantage = .infinity
        }

        if advantage <= config.switchMargin, let best {
            return accept(best, at: time, status: .free)
        }

        vote(for: global.projectedPoint)
        if voteCount >= config.relocateConfirmations {
            return accept(global, at: time, status: .relocated)
        }
        if let best {
            location = best
            locationTime = time
            lastStatus = .free
            return best
        }
        lastStatus = .held
        return IndoorEdgeProjection(
            edgeID: previous.edgeID,
            projectedPoint: previous.projectedPoint,
            distanceToPoint: simd_length(point - previous.projectedPoint),
            alongEdgeDistance: previous.alongEdgeDistance,
            edgeLength: previous.edgeLength,
            headingRadians: previous.headingRadians
        )
    }

    // MARK: - Zustand

    private func accept(_ projection: IndoorEdgeProjection, at time: TimeInterval, status: MapMatchStatus) -> IndoorEdgeProjection {
        location = projection
        locationTime = time
        clearVotes()
        lastStatus = status
        return projection
    }

    private func vote(for point: SIMD2<Float>) {
        if let anchor = voteAnchor, simd_length(point - anchor) <= config.relocateClusterRadiusMeters {
            voteCount += 1
        } else {
            voteAnchor = point
            voteCount = 1
        }
    }

    private func clearVotes() {
        voteAnchor = nil
        voteCount = 0
    }

    // MARK: - Erreichbarkeit

    /// Graphdistanz von der Position zu den Knoten innerhalb der Toleranz (begrenzter Dijkstra, D6).
    private func reachability(from start: IndoorEdgeProjection, allowance: Float) -> [Int: Float] {
        guard let edge = graph.edge(id: start.edgeID) else { return [:] }
        return graph.distances(
            from: [(nodeID: edge.from, cost: start.alongEdgeDistance), (nodeID: edge.to, cost: max(0, start.edgeLength - start.alongEdgeDistance))],
            maxCost: allowance
        )
    }

    private func isReachable(_ candidate: IndoorEdgeProjection, reach: [Int: Float], allowance: Float) -> Bool {
        guard let start = location, let edge = graph.edge(id: candidate.edgeID) else { return false }
        let distance: Float
        if candidate.edgeID == start.edgeID {
            distance = abs(candidate.alongEdgeDistance - start.alongEdgeDistance)
        } else {
            let viaFrom = (reach[edge.from] ?? .infinity) + candidate.alongEdgeDistance
            let viaTo = (reach[edge.to] ?? .infinity) + max(0, candidate.edgeLength - candidate.alongEdgeDistance)
            distance = min(viaFrom, viaTo)
        }
        return distance <= allowance + Self.tieTolerance
    }
}
