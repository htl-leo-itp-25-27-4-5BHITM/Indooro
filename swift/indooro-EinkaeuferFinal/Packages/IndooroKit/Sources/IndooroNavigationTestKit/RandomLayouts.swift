import Foundation
import IndooroModels
import IndooroNavigation
import IndooroPropertyKit

/// A generated store layout: the JSON it was decoded from (stable bytes for one seed), the decoded elements and
/// the entrance centre in map coordinates.
public struct RandomLayout {
    public let gridWidth: Int
    public let gridHeight: Int
    public let elements: [LayoutElement]
    public let json: Data
    /// Centre of the single `entrance` element (bottom row).
    public let entrance: SIMD2<Float>

    public func graph() -> IndoorGraph {
        IndoorGraphBuilder.fromLayout(gridWidth: gridWidth, gridHeight: gridHeight, elements: elements)
    }

    /// The same layout with the elements in another order (JSON is not regenerated).
    public func withElements(_ reordered: [LayoutElement]) -> RandomLayout {
        RandomLayout(gridWidth: gridWidth, gridHeight: gridHeight, elements: reordered, json: json, entrance: entrance)
    }
}

/// Seeded random store layouts in the JSON shape of the fixtures (`gridSize`, `elements`). Foundation, `IndooroModels`
/// and `IndooroNavigation` only. Shared with later changes.
public enum RandomLayouts {
    public static let minGridSide = 6
    public static let maxGridSide = 40

    /// - Parameters:
    ///   - maxGridSide: grid side is drawn from `6...maxGridSide` (clamped to 6...40) for width and height.
    ///   - maxElements: number of shelf and wall elements is drawn from `0...maxElements` (the entrance is extra).
    ///   - density: 0...1; larger values draw larger element footprints, so enclosed shelves and blocked
    ///     corridors occur more often.
    public static func make(
        rng: inout SplitMix64,
        maxGridSide: Int = 40,
        maxElements: Int = 60,
        density: Double = 0.3
    ) -> RandomLayout {
        let upper = min(max(maxGridSide, minGridSide), Self.maxGridSide)
        let width = rng.nextInt(in: minGridSide...upper)
        let height = rng.nextInt(in: minGridSide...upper)
        let footprint = 1 + Int((min(max(density, 0), 1) * 5).rounded())
        let count = rng.nextInt(in: 0...max(0, maxElements))

        // Unique ids, in a random order so that "sorted by id" is not the generation order.
        let ids = rng.shuffle(Array(0..<(count + 1))).map { Int64(1_000 + $0 * 7) }
        var raw: [[String: Any]] = []
        for index in 0..<count {
            var element: [String: Any] = [
                "id": ids[index],
                "type": rng.nextInt(in: 0...3) == 0 ? "wall" : "shelf",
                "x": rng.nextInt(in: 0...(width - 1)),
                "y": rng.nextInt(in: 0...(height - 1)),
                "width": rng.nextInt(in: 1...footprint),
                "height": rng.nextInt(in: 1...footprint),
            ]
            if rng.nextInt(in: 0...9) == 0 {
                element["rotation"] = Double(rng.element(of: [30, 45, 60, -20, 90, 180]))
            }
            raw.append(element)
        }
        let entranceX = rng.nextInt(in: 0...(width - 1))
        raw.append([
            "id": ids[count], "type": "entrance", "x": entranceX, "y": height - 1, "width": 1, "height": 1,
        ])
        let root: [String: Any] = [
            "shopName": "RandomLayout",
            "gridSize": ["width": width, "height": height],
            "elements": raw,
        ]
        // The inputs are plain numbers and strings: serialisation and decoding cannot fail.
        let json = try! JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        let elements = try! JSONDecoder().decode(LayoutData.self, from: json).elements
        return RandomLayout(
            gridWidth: width, gridHeight: height, elements: elements, json: json,
            entrance: SIMD2<Float>(Float(entranceX) + 0.5, Float(height - 1) + 0.5)
        )
    }
}
