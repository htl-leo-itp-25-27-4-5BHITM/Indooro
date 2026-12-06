import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// Requirements "Instructions are generated from route geometry only" and
/// "The current instruction follows the route progress" (change add-guidance-instructions-model).
final class GuidanceRouteTests: XCTestCase {
    private func route(_ points: [(Float, Float)], title: String? = nil, landmarks: [GuidanceLandmark] = []) -> GuidanceRoute {
        GuidanceRoute.make(
            polyline: points.map { SIMD2<Float>($0.0, $0.1) }, stopTitle: title, landmarks: landmarks, config: .default
        )
    }

    private let rightTurn: [(Float, Float)] = [(0, 0), (10, 0), (10, 5)]

    // MARK: Geometry

    func testRightTurnAfterStraightLeg() {
        let r = route(rightTurn)
        XCTAssertEqual(r.steps.count, 2)
        XCTAssertEqual(r.steps[0].maneuver, .turn(.right, .normal))
        assertClose(r.steps[0].arcMeters, 10.0, accuracy: 1e-4)
        XCTAssertEqual(r.steps[1].maneuver, .arrive)
        assertClose(r.steps[1].arcMeters, 15.0, accuracy: 1e-4)
        assertClose(r.totalLengthMeters, 15.0, accuracy: 1e-4)
        assertClose(r.steps[1].legLengthMeters, 5.0, accuracy: 1e-4)
    }

    func testLeftTurn() {
        let r = route([(0, 0), (10, 0), (10, -5)])
        XCTAssertEqual(r.steps[0].maneuver, .turn(.left, .normal))
        assertClose(r.steps[0].arcMeters, 10.0, accuracy: 1e-4)
    }

    func testSlightSharpAndUTurnClasses() {
        XCTAssertEqual(route([(0, 0), (10, 0), (15, 5)]).steps[0].maneuver, .turn(.right, .slight))
        XCTAssertEqual(route([(0, 0), (10, 0), (5, 5)]).steps[0].maneuver, .turn(.right, .sharp))
        XCTAssertEqual(route([(0, 0), (10, 0), (0, 1)]).steps[0].maneuver, .uTurn)
        XCTAssertEqual(route([(0, 0), (10, 0), (15, -5)]).steps[0].maneuver, .turn(.left, .slight))
        XCTAssertEqual(route([(0, 0), (10, 0), (5, -5)]).steps[0].maneuver, .turn(.left, .sharp))
    }

    func testSmallBendIsNotAManeuver() {
        // Deviation: the spec scenario says "about 20.40"; the polyline length is 10 + sqrt(104) = 20.198.
        let r = route([(0, 0), (10, 0), (20, 2)])
        XCTAssertEqual(r.steps.count, 1)
        XCTAssertEqual(r.steps[0].maneuver, .arrive)
        assertClose(r.steps[0].arcMeters, 10 + (104 as Float).squareRoot(), accuracy: 1e-4)
    }

    func testZigzagAroundOneCellGivesNoInstruction() {
        let r = route([(0, 0), (10, 0), (10, 0.4), (20, 0.4)])
        XCTAssertEqual(r.steps.count, 1)
        assertClose(r.steps[0].arcMeters, 20.4, accuracy: 1e-4)
    }

    func testShortLastLegReplacesPreviousVertex() {
        let r = route([(0, 0), (10, 0), (10, 0.5)])
        XCTAssertEqual(r.steps.count, 1)
        XCTAssertEqual(r.steps[0].maneuver, .arrive)
        assertClose(r.steps[0].arcMeters, 10.5, accuracy: 1e-4)
    }

    func testDegenerateInputGivesOneArrivalStepAtZero() {
        let nan = Float.nan
        let inputs: [[(Float, Float)]] = [
            [], [(3, 3)], [(nan, nan), (nan, 1)], [(0, 0), (0.3, 0)], [(1, 1), (1, 1), (1, 1)],
        ]
        for input in inputs {
            let r = route(input)
            XCTAssertEqual(r.steps.count, 1, "\(input)")
            XCTAssertEqual(r.steps[0].maneuver, .arrive)
            assertClose(r.steps[0].arcMeters, 0, accuracy: 1e-6)
            let i = r.instruction(atProgress: 5, positionTrusted: true, config: .default)
            assertClose(i.distanceMeters, 0, accuracy: 1e-6)
        }
    }

    func testNonFinitePointsAreDroppedFromOtherwiseValidRoute() {
        let r = route([(0, 0), (.nan, 2), (10, 0), (10, .infinity), (10, 5)])
        XCTAssertEqual(r.steps.map(\.maneuver), [.turn(.right, .normal), .arrive])
    }

    func testHugeFiniteCoordinatesDoNotTrap() {
        // Finite but enormous coordinates (1e20 m) must not overflow the metre rounding; Float overflow of the
        // leg length (3e38 -> -3e38) must give the degenerate single arrival step.
        let huge = route([(0, 0), (1e20, 0), (1e20, 5)], title: "Milch")
        for progress: Float in [0, 1e19, 1e30, .infinity, -.infinity] {
            let i = huge.instruction(atProgress: progress, positionTrusted: true, config: .default)
            XCTAssertGreaterThanOrEqual(i.distanceMeters, 0)
            XCTAssertFalse(i.text.isEmpty)
        }
        let overflow = route([(0, 0), (3e38, 0), (-3e38, 0)])
        XCTAssertEqual(overflow.steps.map(\.maneuver), [.arrive])
        assertClose(overflow.totalLengthMeters, 0, accuracy: 1e-6)
        XCTAssertEqual(GuidanceText.distance(.infinity), "1 Meter")
        XCTAssertFalse(GuidanceText.distance(Float.greatestFiniteMagnitude).isEmpty)
    }

    func testSameInputTwiceGivesEqualRoutes() {
        let points: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 10), SIMD2(0, 10)]
        let landmarks = [GuidanceLandmark(name: "Backmittel", point: SIMD2(5, 2))]
        let a = GuidanceRoute.make(polyline: points, stopTitle: "Milch", landmarks: landmarks, config: .default)
        let copy = Array(points)
        let b = GuidanceRoute.make(polyline: copy, stopTitle: "Milch", landmarks: landmarks, config: .default)
        XCTAssertEqual(a, b)
    }

    func testGridRouteFromDemoLayout() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        let graph = TestLayouts.demoGraph(layout: layout)
        let entrance = try XCTUnwrap(IndoorGraph.entrancePoint(in: layout.elements))
        let target = SIMD2<Float>(16.5, 13.5)
        let indoor = try XCTUnwrap(graph.shortestRoute(from: entrance, to: target))
        var length: Float = 0
        for i in 1..<indoor.polyline.count {
            let d = indoor.polyline[i] - indoor.polyline[i - 1]
            length += (d.x * d.x + d.y * d.y).squareRoot()
        }
        let r = GuidanceRoute.make(polyline: indoor.polyline, stopTitle: "Mehl", landmarks: [], config: .default)
        XCTAssertFalse(r.steps.isEmpty)
        XCTAssertEqual(r.steps.last?.maneuver, .arrive)
        assertClose(r.steps[r.steps.count - 1].arcMeters, r.totalLengthMeters, accuracy: 1e-4)
        assertClose(r.totalLengthMeters, length, accuracy: 1e-3)
        for i in 1..<r.steps.count {
            XCTAssertGreaterThan(r.steps[i].arcMeters, r.steps[i - 1].arcMeters)
        }
        XCTAssertEqual(r.steps.filter { $0.maneuver == .arrive }.count, 1)
    }

    // MARK: Progress

    func testProgressAtStart() {
        let i = route(rightTurn).instruction(atProgress: 0, positionTrusted: true, config: .default)
        XCTAssertEqual(i.stepIndex, 0)
        XCTAssertEqual(i.maneuver, .turn(.right, .normal))
        assertClose(i.distanceMeters, 10.0, accuracy: 1e-4)
    }

    func testManeuverPassed() {
        let i = route(rightTurn).instruction(atProgress: 9.6, positionTrusted: true, config: .default)
        XCTAssertEqual(i.maneuver, .arrive)
        assertClose(i.distanceMeters, 5.4, accuracy: 1e-4)
    }

    func testProgressOutsideTheRange() {
        let r = route(rightTurn)
        let low = r.instruction(atProgress: -3, positionTrusted: true, config: .default)
        let high = r.instruction(atProgress: 99, positionTrusted: true, config: .default)
        let nan = r.instruction(atProgress: .nan, positionTrusted: true, config: .default)
        assertClose(low.distanceMeters, 10.0, accuracy: 1e-4)
        assertClose(high.distanceMeters, 0.0, accuracy: 1e-4)
        assertClose(nan.distanceMeters, 10.0, accuracy: 1e-4)
        XCTAssertEqual([low.stepIndex, high.stepIndex, nan.stepIndex], [0, 1, 0])
    }

    func testProgressMovesBackwards() {
        let r = route(rightTurn)
        XCTAssertEqual(r.instruction(atProgress: 9.6, positionTrusted: true, config: .default).stepIndex, 1)
        XCTAssertEqual(r.instruction(atProgress: 9.0, positionTrusted: true, config: .default).stepIndex, 0)
        XCTAssertEqual(r.instruction(atProgress: 9.6, positionTrusted: true, config: .default).stepIndex, 1)
    }

    // MARK: Property style

    func testRandomPolylinesKeepInvariantsAndMirrorSwapsSides() {
        var rng = SplitMix64(seed: 40)
        for _ in 0..<200 {
            let count = 2 + Int(rng.next() % 11)
            var points: [SIMD2<Float>] = []
            for _ in 0..<count {
                points.append(SIMD2(Float(rng.nextUnit() * 40), Float(rng.nextUnit() * 60)))
            }
            let r = GuidanceRoute.make(polyline: points, stopTitle: nil, landmarks: [], config: .default)
            let mirrored = GuidanceRoute.make(
                polyline: points.map { SIMD2(-$0.x, $0.y) }, stopTitle: nil, landmarks: [], config: .default
            )
            XCTAssertEqual(r.steps.last?.maneuver, .arrive)
            XCTAssertEqual(r.steps.count, mirrored.steps.count)
            for i in 1..<r.steps.count {
                XCTAssertGreaterThan(r.steps[i].arcMeters, r.steps[i - 1].arcMeters)
            }
            for k in 0...20 {
                let progress = r.totalLengthMeters * Float(k) / 20
                let a = r.instruction(atProgress: progress, positionTrusted: true, config: .default)
                let b = mirrored.instruction(atProgress: progress, positionTrusted: true, config: .default)
                XCTAssertGreaterThanOrEqual(a.distanceMeters, 0)
                XCTAssertEqual(a.distanceMeters, b.distanceMeters)
                XCTAssertEqual(a.stepIndex, b.stepIndex)
                XCTAssertEqual(Self.swapped(a.maneuver), b.maneuver)
            }
        }
    }

    private static func swapped(_ m: GuidanceManeuver) -> GuidanceManeuver {
        if case let .turn(side, sharpness) = m { return .turn(side == .left ? .right : .left, sharpness) }
        return m
    }
}
