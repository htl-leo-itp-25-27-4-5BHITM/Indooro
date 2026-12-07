import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// G4 to G6: layout graph construction, route cost and `unreachableShelves` on generated layouts.
enum GraphRoutingProperties {
    static func randomPoint(_ rng: inout SplitMix64, in layout: RandomLayout) -> SIMD2<Float> {
        SIMD2<Float>(
            Float(rng.nextDouble(in: -1...Double(layout.gridWidth + 1))),
            Float(rng.nextDouble(in: -1...Double(layout.gridHeight + 1)))
        )
    }

    // MARK: G4

    struct Signature: Equatable {
        let nodes: [[Float]]
        let edges: [[Float]]
    }

    /// Node set and edge set as sorted arrays (never as `Set`, whose iteration order is not defined).
    static func signature(_ graph: IndoorGraph) -> Signature {
        Signature(
            nodes: graph.nodes.sorted { $0.id < $1.id }.map { [Float($0.id), $0.mapPoint.x, $0.mapPoint.y, Float($0.floor)] },
            edges: graph.edges.sorted { $0.id < $1.id }.map { [Float($0.id), Float($0.from), Float($0.to), $0.cost] }
        )
    }

    static func g4(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G4", iterations: 60, environment: environment) { rng, index in
            let layout = RandomLayouts.make(
                rng: &rng, maxGridSide: growingSize(caseIndex: index, minimum: 6, maximum: 40),
                maxElements: 60, density: rng.nextUnit()
            )
            let reference = layout.graph()
            let variants = [
                layout.elements.reversed() as [LayoutElement],
                rng.shuffle(layout.elements),
            ]
            let start = randomPoint(&rng, in: layout), end = randomPoint(&rng, in: layout)
            let referenceRoute = reference.shortestRoute(from: start, to: end)
            for (number, elements) in variants.enumerated() {
                let graph = layout.withElements(elements).graph()
                if signature(graph) != signature(reference) { return "variant \(number): node or edge set differs" }
                let route = graph.shortestRoute(from: start, to: end)
                if (route == nil) != (referenceRoute == nil) { return "variant \(number): route existence differs" }
                if let route, let referenceRoute, route.totalCost != referenceRoute.totalCost || route.nodeIDs != referenceRoute.nodeIDs {
                    return "variant \(number): route cost \(route.totalCost) vs \(referenceRoute.totalCost)"
                }
            }
            let nodeIDs = Set(reference.nodes.map(\.id))
            for edge in reference.edges {
                if !nodeIDs.contains(edge.from) || !nodeIDs.contains(edge.to) { return "edge \(edge.id) has an unknown endpoint" }
                var length: Float = 0
                for pair in zip(edge.polyline, edge.polyline.dropFirst()) {
                    let d = pair.0 - pair.1
                    length += (d.x * d.x + d.y * d.y).squareRoot()
                }
                if !(edge.cost > 0) || edge.cost < length - 1e-3 { return "edge \(edge.id) cost \(edge.cost) for polyline length \(length)" }
            }
            return nil
        }
    }

    // MARK: G5

    static func g5(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G5", iterations: 60, environment: environment) { rng, index in
            let layout = RandomLayouts.make(
                rng: &rng, maxGridSide: growingSize(caseIndex: index, minimum: 6, maximum: 40),
                maxElements: 60, density: rng.nextUnit()
            )
            let graph = layout.graph()
            for _ in 0..<4 {
                let a = randomPoint(&rng, in: layout), b = randomPoint(&rng, in: layout)
                let forward = graph.shortestRoute(from: a, to: b, turnPenalty: 0)
                let backward = graph.shortestRoute(from: b, to: a, turnPenalty: 0)
                if (forward == nil) != (backward == nil) { return "route exists in one direction only for \(a), \(b)" }
                guard let forward, let backward else { continue }
                if abs(forward.totalCost - backward.totalCost) > 1e-3 { return "cost \(forward.totalCost) vs reverse \(backward.totalCost) for \(a), \(b)" }

                // Route structure.
                guard let startNode = graph.nearestNode(to: a), let endNode = graph.nearestNode(to: b) else { return "route without nearest nodes" }
                if forward.nodeIDs.first != startNode.id || forward.nodeIDs.last != endNode.id { return "route does not run from nearest node to nearest node" }
                if forward.edgeIDs.count != forward.nodeIDs.count - 1 { return "edge and node counts do not match" }
                for (position, edgeID) in forward.edgeIDs.enumerated() {
                    guard let edge = graph.edge(id: edgeID) else { return "unknown edge \(edgeID)" }
                    let pair = Set([forward.nodeIDs[position], forward.nodeIDs[position + 1]])
                    if pair != Set([edge.from, edge.to]) { return "edge \(edgeID) does not connect route nodes \(pair)" }
                }
                let straight = (endNode.mapPoint - startNode.mapPoint)
                if forward.totalCost < (straight.x * straight.x + straight.y * straight.y).squareRoot() - 1e-3 {
                    return "route cost \(forward.totalCost) is below the straight distance between its end nodes"
                }

                // Consistency with the Dijkstra distances (no turn penalty).
                let reach = graph.distances(fromNodeID: startNode.id)
                guard let direct = reach[endNode.id] else { return "route exists but distances has no entry for the end node" }
                if abs(direct - forward.totalCost) > 1e-3 { return "distances \(direct) vs route cost \(forward.totalCost)" }

                // The default turn penalty never makes a route cheaper.
                if let penalised = graph.shortestRoute(from: a, to: b), penalised.totalCost < forward.totalCost - 1e-3 {
                    return "penalised cost \(penalised.totalCost) below zero-penalty cost \(forward.totalCost)"
                }
            }

            // Triangle inequality over node triples.
            let nodes = graph.nodes.sorted { $0.id < $1.id }
            if nodes.count >= 3 {
                for _ in 0..<4 {
                    let a = rng.element(of: nodes).id, b = rng.element(of: nodes).id, c = rng.element(of: nodes).id
                    let fromA = graph.distances(fromNodeID: a), fromB = graph.distances(fromNodeID: b)
                    if let ab = fromA[b], let bc = fromB[c] {
                        guard let ac = fromA[c] else { return "\(c) reachable from \(b) and \(b) from \(a), but not \(c) from \(a)" }
                        if ac > ab + bc + 1e-3 { return "d(\(a),\(c)) = \(ac) > d(\(a),\(b)) + d(\(b),\(c)) = \(ab + bc)" }
                    }
                    if let ab = fromA[b], let ba = fromB[a], abs(ab - ba) > 1e-3 { return "distances not symmetric: \(ab) vs \(ba)" }
                }
            }
            return nil
        }
    }

    // MARK: G6

    /// Connected component of `start` over `graph.edges` (independent of `distances` and `shortestRoute`).
    static func component(of start: Int, in graph: IndoorGraph) -> Set<Int> {
        var neighbours: [Int: [Int]] = [:]
        for edge in graph.edges {
            neighbours[edge.from, default: []].append(edge.to)
            neighbours[edge.to, default: []].append(edge.from)
        }
        var seen: Set<Int> = [start]
        var queue = [start]
        while let next = queue.popLast() {
            for other in neighbours[next] ?? [] where seen.insert(other).inserted { queue.append(other) }
        }
        return seen
    }

    static func g6(environment: PropertyEnvironment = .current) throws -> PropertyFailure? {
        try forAll("G6", iterations: 60, environment: environment) { rng, index in
            var layout = RandomLayouts.make(
                rng: &rng, maxGridSide: growingSize(caseIndex: index, minimum: 6, maximum: 40),
                maxElements: 60, density: rng.nextUnit()
            )
            var elements = layout.elements
            if rng.nextBool() {
                // A full-width wall line splits the floor, so some shelves are certainly unreachable.
                let row = rng.nextInt(in: 1...(layout.gridHeight - 2))
                let json = #"{"id":999999,"type":"wall","x":0,"y":\#(row),"width":\#(layout.gridWidth),"height":1}"#
                elements.append(try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8)))
                layout = layout.withElements(elements)
            }
            let graph = IndoorGraphBuilder.fromLayout(gridWidth: layout.gridWidth, gridHeight: layout.gridHeight, elements: elements)
            let reported = graph.unreachableShelves(in: elements, from: layout.entrance).map(\.id)

            var expected: [Int64] = []
            let startNode = graph.nearestNode(to: layout.entrance)
            let reachable = startNode.map { component(of: $0.id, in: graph) } ?? []
            for element in elements where element.type != "beacon" && element.type != "entrance" && !element.isAnchor {
                let center = SIMD2<Float>(Float(element.x + (element.width ?? 1) / 2), Float(element.y + (element.height ?? 1) / 2))
                if let target = graph.nearestNode(to: center), reachable.contains(target.id) { continue }
                expected.append(element.id)
            }
            if reported != expected { return "unreachableShelves \(reported) vs independent connectivity \(expected)" }
            return nil
        }
    }
}

final class GraphRoutingPropertyTests: XCTestCase {
    func testG4GraphAndRouteDoNotDependOnElementOrder() {
        assertProperty(GraphRoutingProperties.g4())
    }

    func testG5SymmetryTriangleInequalityAndRouteStructure() {
        assertProperty(GraphRoutingProperties.g5())
    }

    func testG6UnreachableShelvesEqualNoRoute() throws {
        assertProperty(try GraphRoutingProperties.g6())
    }

    /// Guards against a vacuous G6: the generator must produce layouts with unreachable shelves and with none.
    func testG6GeneratorCoversReachableAndUnreachableCases() throws {
        var withUnreachable = 0, without = 0
        for seed in 0..<60 {
            var rng = SplitMix64(seed: UInt64(seed))
            let layout = RandomLayouts.make(rng: &rng, density: 0.6)
            let row = rng.nextInt(in: 1...(layout.gridHeight - 2))
            let json = #"{"id":999999,"type":"wall","x":0,"y":\#(row),"width":\#(layout.gridWidth),"height":1}"#
            // As in G6: the splitting wall is added for half of the layouts only.
            let elements = layout.elements + (seed % 2 == 0 ? [try JSONDecoder().decode(LayoutElement.self, from: Data(json.utf8))] : [])
            let graph = IndoorGraphBuilder.fromLayout(gridWidth: layout.gridWidth, gridHeight: layout.gridHeight, elements: elements)
            if graph.unreachableShelves(in: elements, from: layout.entrance).isEmpty { without += 1 } else { withUnreachable += 1 }
        }
        XCTAssertGreaterThan(withUnreachable, 5)
        XCTAssertGreaterThan(without, 5)
    }
}
