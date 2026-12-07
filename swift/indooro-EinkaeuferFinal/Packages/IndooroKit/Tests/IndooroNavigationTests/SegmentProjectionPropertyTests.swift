import Foundation
import IndooroModels
import IndooroNavigationTestKit
import XCTest
@testable import IndooroNavigation

/// G2: `IndoorGraph.project(point:onto:)`; G3: `IndoorGraph.nearestNode` against a brute-force scan.
enum SegmentProjectionProperties {
    static func distance(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
        let d = a - b
        return (d.x * d.x + d.y * d.y).squareRoot()
    }

    /// Distance from `point` to the segment `a`-`b`, computed independently of the production code (double precision).
    static func distanceToSegment(_ point: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Double {
        let p = SIMD2<Double>(Double(point.x), Double(point.y))
        let s = SIMD2<Double>(Double(a.x), Double(a.y))
        let e = SIMD2<Double>(Double(b.x), Double(b.y))
        let d = e - s
        let lengthSquared = d.x * d.x + d.y * d.y
        let t = lengthSquared == 0 ? 0 : max(0, min(1, ((p - s).x * d.x + (p - s).y * d.y) / lengthSquared))
        let q = s + d * t
        return ((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y)).squareRoot()
    }

    static func distanceToPolyline(_ point: SIMD2<Float>, _ polyline: [SIMD2<Float>]) -> Double {
        zip(polyline, polyline.dropFirst()).map { distanceToSegment(point, $0, $1) }.min() ?? .infinity
    }

    static func twoNodeGraph(_ polyline: [SIMD2<Float>]) -> (IndoorGraph, IndoorGraphEdge) {
        let length = zip(polyline, polyline.dropFirst()).reduce(Float(0)) { $0 + distance($1.0, $1.1) }
        let edge = IndoorGraphEdge(id: 7, from: 1, to: 2, polyline: polyline, type: .corridor, cost: length)
        let graph = IndoorGraph(
            nodes: [IndoorGraphNode(id: 1, mapPoint: polyline[0], floor: 0), IndoorGraphNode(id: 2, mapPoint: polyline[polyline.count - 1], floor: 0)],
            edges: [edge]
        )
        return (graph, edge)
    }

    static func g2(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G2", iterations: 200, environment: environment) { rng, _ in
            let polyline = randomPolyline(&rng, count: rng.nextInt(in: 2...8), extent: 30, minimumSegment: 0.05)
            let (graph, edge) = twoNodeGraph(polyline)
            let query = SIMD2<Float>(Float(rng.nextDouble(in: -10...40)), Float(rng.nextDouble(in: -10...40)))
            guard let projection = graph.project(point: query, onto: edge) else { return "no projection for \(polyline)" }
            let tolerance: Float = 1e-3

            let onLine = distanceToPolyline(projection.projectedPoint, polyline)
            if onLine >= 1e-3 { return "projected point is \(onLine) away from the polyline" }
            if abs(distance(projection.projectedPoint, query) - projection.distanceToPoint) > tolerance {
                return "distanceToPoint \(projection.distanceToPoint) differs from |query - projected|"
            }
            for vertex in polyline where projection.distanceToPoint > distance(vertex, query) + tolerance {
                return "distance \(projection.distanceToPoint) is larger than the distance \(distance(vertex, query)) to vertex \(vertex)"
            }
            if Double(projection.distanceToPoint) > distanceToPolyline(query, polyline) + 1e-3 {
                return "distance \(projection.distanceToPoint) is larger than the true distance to the polyline"
            }
            if projection.alongEdgeDistance < 0 || projection.alongEdgeDistance > projection.edgeLength + tolerance {
                return "along \(projection.alongEdgeDistance) outside 0...\(projection.edgeLength)"
            }
            guard let again = graph.project(point: projection.projectedPoint, onto: edge) else { return "no second projection" }
            if distance(again.projectedPoint, projection.projectedPoint) > tolerance || again.distanceToPoint > tolerance {
                return "projection is not idempotent: \(projection.projectedPoint) -> \(again.projectedPoint), distance \(again.distanceToPoint)"
            }

            // A point taken from the polyline projects onto itself.
            let segment = rng.nextInt(in: 0...(polyline.count - 2))
            let t = Float(rng.nextUnit())
            let onPolyline = polyline[segment] + (polyline[segment + 1] - polyline[segment]) * t
            if let hit = graph.project(point: onPolyline, onto: edge), hit.distanceToPoint > tolerance {
                return "point on the polyline has distance \(hit.distanceToPoint)"
            }
            return nil
        }
    }

    /// Random node set (two floors, coordinates in steps of 0.5 so exact ties occur) and a brute-force comparison.
    static func g3(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("G3", iterations: 200, environment: environment) { rng, index in
            let count = rng.nextInt(in: 0...growingSize(caseIndex: index, minimum: 1, maximum: 60))
            let ids = rng.shuffle(Array(0..<(count + 1))).map { $0 * 3 + 1 }
            let nodes = (0..<count).map { position in
                IndoorGraphNode(
                    id: ids[position],
                    mapPoint: SIMD2<Float>(Float(rng.nextInt(in: 0...24)) / 2, Float(rng.nextInt(in: 0...24)) / 2),
                    floor: rng.nextInt(in: 0...3) == 0 ? 1 : 0
                )
            }
            let graph = IndoorGraph(nodes: nodes, edges: [])
            let query = SIMD2<Float>(Float(rng.nextInt(in: -4...28)) / 2, Float(rng.nextInt(in: -4...28)) / 2)
            let floor = rng.nextBool() ? 0 : 1
            let maxDistance: Float? = rng.nextBool() ? nil : Float(rng.nextInt(in: 0...12)) / 2

            func squared(_ node: IndoorGraphNode) -> Float {
                let d = node.mapPoint - query
                return d.x * d.x + d.y * d.y
            }
            var candidates = nodes.filter { $0.floor == floor }
            if let maxDistance { candidates = candidates.filter { squared($0) <= maxDistance * maxDistance } }
            let expected: Int?
            if let minimum = candidates.map(squared).min() {
                expected = candidates.filter { squared($0) <= minimum + 1e-6 }.map(\.id).min()
            } else {
                expected = nil
            }
            let actual = graph.nearestNode(to: query, floor: floor, maxDistance: maxDistance)?.id
            if actual != expected {
                return "nearestNode(\(query), floor \(floor), max \(String(describing: maxDistance))) = \(String(describing: actual)), brute force \(String(describing: expected))"
            }
            return nil
        }
    }
}

final class SegmentProjectionPropertyTests: XCTestCase {
    func testG2ProjectionBoundsAndIdempotence() {
        assertProperty(SegmentProjectionProperties.g2())
    }

    func testG3NearestNodeEqualsBruteForce() {
        assertProperty(SegmentProjectionProperties.g3())
    }

    func testProjectionOntoDegenerateEdgeReturnsNil() {
        let graph = IndoorGraph(nodes: [], edges: [])
        let edge = IndoorGraphEdge(id: 1, from: 1, to: 2, polyline: [SIMD2<Float>(1, 1)], type: .corridor, cost: 0)
        XCTAssertNil(graph.project(point: .zero, onto: edge))
    }
}
