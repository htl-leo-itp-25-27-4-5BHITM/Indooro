import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// G7: `TourPlanner.order` on generated obstacle layouts (`TourPlannerTests` covers open grids and stays unchanged).
enum TourOrderProperties {
    static func g7(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G7", iterations: 60, environment: environment) { rng, index in
            let layout = RandomLayouts.make(
                rng: &rng, maxGridSide: growingSize(caseIndex: index, minimum: 6, maximum: 40),
                maxElements: 60, density: rng.nextUnit()
            )
            let graph = layout.graph()
            let count = rng.nextInt(in: 0...growingSize(caseIndex: index, minimum: 1, maximum: 25))
            let stops = (0..<count).map { number in
                TourPlanStop(
                    id: "S\(number)", title: "T\(rng.nextInt(in: 0...5))",
                    mapPoint: SIMD2<Float>(
                        Float(rng.nextDouble(in: 0...Double(layout.gridWidth))), Float(rng.nextDouble(in: 0...Double(layout.gridHeight)))
                    ),
                    orderSeed: rng.nextInt(in: 0...4)
                )
            }
            let start = layout.entrance
            let ordered = TourPlanner.order(stops: stops, start: start, graph: graph, mode: .optimized)

            if ordered.map(\.id).sorted() != stops.map(\.id).sorted() { return "result is not a permutation of the \(count) stops" }
            if TourPlanner.order(stops: stops, start: start, graph: graph, mode: .optimized).map(\.id) != ordered.map(\.id) {
                return "second call gave another order"
            }
            let listed = TourPlanner.listOrder(stops).map(\.id)
            if TourPlanner.order(stops: stops, start: start, graph: graph, mode: .listOrder).map(\.id) != listed {
                return "mode listOrder differs from listOrder"
            }

            // Unreachable stops come last, in list order (reachability from the independent distance map).
            let distances = graph.distances(from: start)
            func reachable(_ stop: TourPlanStop) -> Bool {
                graph.nearestNode(to: stop.routeTarget ?? stop.mapPoint).flatMap { distances[$0.id] } != nil
            }
            let reachableCount = stops.filter(reachable).count
            if count > 1, reachableCount > 0 {
                let tail = ordered.suffix(count - reachableCount)
                if tail.contains(where: reachable) { return "a reachable stop is among the last \(count - reachableCount)" }
                let expectedTail = listed.filter { id in !reachable(stops.first { $0.id == id }!) }
                if tail.map(\.id) != expectedTail { return "unreachable stops \(tail.map(\.id)) are not in list order \(expectedTail)" }
            }

            if count > 1 {
                let nearest = TourPlanner.nearestNeighborOrder(stops: stops, start: start, graph: graph)
                let nearestLength = TourPlanner.pathLength(of: nearest, start: start, graph: graph)
                let optimisedLength = TourPlanner.pathLength(of: ordered, start: start, graph: graph)
                if optimisedLength > nearestLength + 0.001 { return "optimised length \(optimisedLength) exceeds nearest neighbour \(nearestLength)" }
            }
            return nil
        }
    }
}

final class TourOrderPropertyTests: XCTestCase {
    func testG7TourOrderIsPermutationDeterministicAndNeverLongerThanNearestNeighbour() {
        assertProperty(TourOrderProperties.g7())
    }
}
