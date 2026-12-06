import IndooroModels
import Foundation
#if canImport(simd)
import simd
#endif

// Textual turn-by-turn guidance derived from route geometry only (change add-guidance-instructions-model).
// Pure value types: no clock, no I/O, no heading. Map coordinates: metres, origin top left, y grows downwards,
// so a walker moving to +x and then to +y turns right.

public enum GuidanceSide: String, Equatable, Sendable { case left, right }
public enum GuidanceSharpness: String, Equatable, Sendable { case slight, normal, sharp }

public enum GuidanceManeuver: Equatable, Sendable {
    case turn(GuidanceSide, GuidanceSharpness)
    case uTurn
    case arrive
}

/// All thresholds are provisional prototype values, not validated with customers and not measured.
public struct GuidanceConfig: Equatable, Sendable {
    /// Below this turn angle (degrees) the walker continues straight.
    public var straightMaxDegrees: Double = 30 // provisional
    public var slightMaxDegrees: Double = 60 // provisional
    public var normalMaxDegrees: Double = 120 // provisional
    public var uTurnMinDegrees: Double = 165 // provisional
    /// A polyline shorter than this has only an arrival step.
    public var minRouteMeters: Float = 0.5 // provisional
    /// Points closer than this to the last kept point are merged away (zigzag suppression).
    public var minLegMeters: Float = 1.0 // provisional
    /// A maneuver counts as passed when it is at most this far ahead of the progress.
    public var passMeters: Float = 0.5 // provisional
    /// Below this distance the text says "Jetzt".
    public var nowMeters: Float = 2.0 // provisional
    public var detailMinMeters: Float = 5.0 // provisional
    public var followUpMeters: Float = 15.0 // provisional
    public var announceAtMeters: [Float] = [10.0, 3.0] // provisional
    public var landmarkMaxDistanceMeters: Float = 2.5 // provisional
    public var landmarkMinLegMeters: Float = 3.0 // provisional
    public var landmarkTypes: [String] = ["shelf", "cooler", "freezer"] // provisional
    public var ignoredLabels: [String] = ["Leer"] // provisional

    public init() {}

    public static let `default` = GuidanceConfig()
}

public struct GuidanceStep: Equatable, Sendable {
    public let index: Int
    public let maneuver: GuidanceManeuver
    /// Position of the maneuver along the polyline (metres).
    public let arcMeters: Float
    /// Length of the leg that ends at this maneuver.
    public let legLengthMeters: Float
    /// Area name of that leg, nil when no landmark qualifies.
    public let legAreaName: String?

    public init(index: Int, maneuver: GuidanceManeuver, arcMeters: Float, legLengthMeters: Float, legAreaName: String?) {
        self.index = index
        self.maneuver = maneuver
        self.arcMeters = arcMeters
        self.legLengthMeters = legLengthMeters
        self.legAreaName = legAreaName
    }
}

public struct GuidanceLandmark: Equatable, Sendable {
    public let name: String
    public let point: SIMD2<Float>

    public init(name: String, point: SIMD2<Float>) {
        self.name = name
        self.point = point
    }

    /// Landmarks from labelled shelves, coolers and freezers. Placeholder and blank labels are dropped.
    /// The point is the element centre; rotation about the centre does not move it.
    public static func landmarks(from elements: [LayoutElement], config: GuidanceConfig = .default) -> [GuidanceLandmark] {
        let ignored = Set(config.ignoredLabels.map { $0.lowercased() })
        var result: [GuidanceLandmark] = []
        for element in elements where config.landmarkTypes.contains(element.type) {
            guard let raw = element.label else { continue }
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty || ignored.contains(name.lowercased()) { continue }
            let w = element.width ?? 1
            let h = element.height ?? 1
            let point = SIMD2<Float>(Float(element.x + w / 2), Float(element.y + h / 2))
            result.append(GuidanceLandmark(name: name, point: point))
        }
        return result
    }
}

public struct GuidanceInstruction: Equatable, Sendable {
    public let stepIndex: Int
    public let maneuver: GuidanceManeuver
    /// Distance to the maneuver along the route, never negative.
    public let distanceMeters: Float
    public let text: String
    public let detailText: String?
    public let accessibilityLabel: String
    /// True when the position is not trusted.
    public let isApproximate: Bool

    public init(
        stepIndex: Int, maneuver: GuidanceManeuver, distanceMeters: Float, text: String,
        detailText: String?, accessibilityLabel: String, isApproximate: Bool
    ) {
        self.stepIndex = stepIndex
        self.maneuver = maneuver
        self.distanceMeters = distanceMeters
        self.text = text
        self.detailText = detailText
        self.accessibilityLabel = accessibilityLabel
        self.isApproximate = isApproximate
    }
}

public struct GuidanceRoute: Equatable, Sendable {
    /// Always ends with exactly one `.arrive` step.
    public let steps: [GuidanceStep]
    public let totalLengthMeters: Float
    public let stopTitle: String?

    public static func make(
        polyline: [SIMD2<Float>],
        stopTitle: String?,
        landmarks: [GuidanceLandmark],
        config: GuidanceConfig = .default
    ) -> GuidanceRoute {
        // D3 step 1: drop non-finite points and consecutive duplicates.
        var points: [SIMD2<Float>] = []
        var arcs: [Float] = []
        for p in polyline where p.x.isFinite && p.y.isFinite {
            if let last = points.last {
                let d = distance(last, p)
                if d < 1e-4 { continue }
                arcs.append(arcs[arcs.count - 1] + d)
            } else {
                arcs.append(0)
            }
            points.append(p)
        }
        let total = arcs.last ?? 0
        guard points.count >= 2, total.isFinite, total >= config.minRouteMeters else {
            let step = GuidanceStep(index: 0, maneuver: .arrive, arcMeters: 0, legLengthMeters: 0, legAreaName: nil)
            return GuidanceRoute(steps: [step], totalLengthMeters: 0, stopTitle: stopTitle)
        }

        // D3 step 2: compact. Keep a point only when far enough from the last kept one.
        var kept: [Int] = [0]
        for i in 1..<points.count where distance(points[kept[kept.count - 1]], points[i]) >= config.minLegMeters {
            kept.append(i)
        }
        let lastIndex = points.count - 1
        if kept[kept.count - 1] != lastIndex {
            if kept.count > 1 {
                kept[kept.count - 1] = lastIndex
            } else {
                kept.append(lastIndex)
            }
        }

        // D3 step 3: classify interior vertices; straight ones are dropped.
        var maneuvers: [(arc: Float, maneuver: GuidanceManeuver)] = []
        if kept.count > 2 {
            for k in 1..<(kept.count - 1) {
                let d1 = points[kept[k]] - points[kept[k - 1]]
                let d2 = points[kept[k + 1]] - points[kept[k]]
                if let m = classify(d1, d2, config) {
                    maneuvers.append((arcs[kept[k]], m))
                }
            }
        }
        maneuvers.append((total, .arrive))

        // Legs and area names.
        var steps: [GuidanceStep] = []
        var legStart: Float = 0
        for (i, entry) in maneuvers.enumerated() {
            let length = entry.arc - legStart
            var name: String?
            if length >= config.landmarkMinLegMeters {
                let mid = pointAt(arc: legStart + length / 2, points: points, arcs: arcs)
                name = nearestLandmark(to: mid, in: landmarks, config: config)
            }
            steps.append(GuidanceStep(
                index: i, maneuver: entry.maneuver, arcMeters: entry.arc, legLengthMeters: length, legAreaName: name
            ))
            legStart = entry.arc
        }
        return GuidanceRoute(steps: steps, totalLengthMeters: total, stopTitle: stopTitle)
    }

    /// Stateless: the instruction for the first step still ahead of `atProgress` (D4).
    public func instruction(
        atProgress progress: Float,
        positionTrusted: Bool,
        config: GuidanceConfig = .default
    ) -> GuidanceInstruction {
        var p = progress.isNaN ? 0 : progress
        p = min(max(p, 0), totalLengthMeters)
        let step = steps.first { $0.arcMeters - p > config.passMeters } ?? steps[steps.count - 1]
        let distance = max(0, step.arcMeters - p)

        let text: String
        if step.maneuver == .arrive {
            text = GuidanceText.arrivalText(title: stopTitle, distanceMeters: distance, config: config)
        } else {
            text = GuidanceText.turnText(
                step.maneuver, distanceMeters: distance, approximate: !positionTrusted, config: config
            )
        }
        let detail: String? = {
            guard let name = step.legAreaName, distance >= config.detailMinMeters else { return nil }
            return GuidanceText.detailText(areaName: name)
        }()
        var followUp: String?
        if step.maneuver != .arrive, step.index + 1 < steps.count {
            let next = steps[step.index + 1]
            if next.maneuver != .arrive, next.arcMeters - step.arcMeters <= config.followUpMeters {
                followUp = GuidanceText.followUpText(next.maneuver)
            }
        }
        return GuidanceInstruction(
            stepIndex: step.index,
            maneuver: step.maneuver,
            distanceMeters: distance,
            text: text,
            detailText: detail,
            accessibilityLabel: GuidanceText.accessibilityLabel(text: text, detail: detail, followUp: followUp),
            isApproximate: !positionTrusted
        )
    }

    // MARK: Helpers

    private static func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let d = b - a
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    /// D2. nil means straight on.
    private static func classify(_ d1: SIMD2<Float>, _ d2: SIMD2<Float>, _ config: GuidanceConfig) -> GuidanceManeuver? {
        let ax = Double(d1.x), ay = Double(d1.y), bx = Double(d2.x), by = Double(d2.y)
        let cross = ax * by - ay * bx
        let dot = ax * bx + ay * by
        let angle = atan2(cross, dot) * 180 / Double.pi
        guard angle.isFinite else { return nil }
        let a = abs(angle)
        if a < config.straightMaxDegrees { return nil }
        if a >= config.uTurnMinDegrees { return .uTurn }
        let side: GuidanceSide = cross > 0 ? .right : .left
        if a < config.slightMaxDegrees { return .turn(side, .slight) }
        if a < config.normalMaxDegrees { return .turn(side, .normal) }
        return .turn(side, .sharp)
    }

    private static func pointAt(arc: Float, points: [SIMD2<Float>], arcs: [Float]) -> SIMD2<Float> {
        for i in 1..<points.count where arcs[i] >= arc {
            let segment = arcs[i] - arcs[i - 1]
            let t = segment > 0 ? (arc - arcs[i - 1]) / segment : 0
            return points[i - 1] + (points[i] - points[i - 1]) * t
        }
        return points[points.count - 1]
    }

    /// D6: nearest landmark within range; ties (within 1e-5 m) by smaller name, then input order.
    private static func nearestLandmark(
        to point: SIMD2<Float>, in landmarks: [GuidanceLandmark], config: GuidanceConfig
    ) -> String? {
        var best: (name: String, distance: Float)?
        for landmark in landmarks {
            let d = distance(point, landmark.point)
            guard d <= config.landmarkMaxDistanceMeters else { continue }
            if let b = best {
                if d < b.distance - 1e-5 || (abs(d - b.distance) <= 1e-5 && landmark.name < b.name) {
                    best = (landmark.name, d)
                }
            } else {
                best = (landmark.name, d)
            }
        }
        return best?.name
    }
}

/// D7: decides when an instruction is announced (VoiceOver). No clock; the UI calls `reset()` on a new route.
public struct GuidanceAnnouncementPolicy: Equatable, Sendable {
    public let announceAtMeters: [Float]
    private var lastStepIndex: Int?
    private var announcedBands: Set<Float> = []

    public init(announceAtMeters: [Float] = GuidanceConfig.default.announceAtMeters) {
        self.announceAtMeters = announceAtMeters
    }

    public mutating func shouldAnnounce(_ instruction: GuidanceInstruction) -> Bool {
        if instruction.isApproximate { return false }
        let d = instruction.distanceMeters
        let bandsAtOrAbove = announceAtMeters.filter { $0 >= d }
        if lastStepIndex != instruction.stepIndex {
            lastStepIndex = instruction.stepIndex
            announcedBands = Set(bandsAtOrAbove)
            return true
        }
        let fresh = bandsAtOrAbove.filter { !announcedBands.contains($0) }
        if fresh.isEmpty { return false }
        announcedBands.formUnion(bandsAtOrAbove)
        return true
    }

    public mutating func reset() {
        lastStepIndex = nil
        announcedBands = []
    }
}
