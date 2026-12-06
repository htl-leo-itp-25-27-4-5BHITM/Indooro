import Foundation
#if canImport(simd)
import simd
#endif
import IndooroModels

/// Gang-Segmente des Raummodells `spatial-store-model` (Requirement "Aisle segments"; Referenz
/// `spatial/reference/spatial_model.py::_aisles`, Vektoren `spatial/vectors/aisles.json`). Reine Funktion von Gitter und Elementen.
/// Dieselben blockierenden Zellen wie `ShelfAccessCells` (Abweichungen des iOS-Graphen: `spatial/DIVERGENCES.md`; das optionale
/// `boundary` des Layouts wird nicht abgeleitet). Liefert den Gang-Lookup fuer `NavigationSessionCore` (`NavigationAisleLookup`).
public struct SpatialAisles: Sendable {
    /// Ein inklusiver horizontaler Lauf `[y, x0, x1]`.
    public struct Run: Equatable, Sendable {
        public let y: Int, x0: Int, x1: Int
    }

    public struct Segment: Equatable, Sendable {
        /// Stabile Id: Orientierungsbuchstabe plus erste Zelle in Zeilenreihenfolge (`V2_0`, `H0_2`).
        public let id: String
        public let isVertical: Bool
        public let cellCount: Int
        public let minWidth: Int
        public let maxWidth: Int
        /// Komponenten-Id `k<n>` (Nummer nach erster Zelle in Zeilenreihenfolge).
        public let componentID: String
        public let runs: [Run]
    }

    /// Gaenge in Zeilenreihenfolge ihrer ersten Zellen.
    public let segments: [Segment]
    private let labelByCell: [GridPoint: Int]

    /// `aisleReach`: Standardwert des Raummodells (3, provisorisch).
    public init(gridWidth: Int, gridHeight: Int, elements: [LayoutElement], aisleReach: Int = 3) {
        let cols = max(gridWidth, 0), rows = max(gridHeight, 0)
        var blocked: Set<GridPoint> = []
        for element in elements where element.type != "beacon" && element.type != "entrance" && !element.isAnchor {
            blocked.formUnion(IndoorGraphBuilder.footprintCells(of: element, gridWidth: cols, gridHeight: rows))
        }
        func isWalkable(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < cols && y < rows && !blocked.contains(GridPoint(x: x, y: y))
        }

        // Komponenten (4-zusammenhaengend, Nummer nach erster Zelle in Zeilenreihenfolge).
        var componentOf: [GridPoint: Int] = [:]
        var componentCount = 0
        for y in 0..<rows {
            for x in 0..<cols where isWalkable(x, y) && componentOf[GridPoint(x: x, y: y)] == nil {
                componentOf[GridPoint(x: x, y: y)] = componentCount
                var queue = [GridPoint(x: x, y: y)]
                var head = 0
                while head < queue.count {
                    let cell = queue[head]
                    head += 1
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where isWalkable(cell.x + dx, cell.y + dy) {
                        let next = GridPoint(x: cell.x + dx, y: cell.y + dy)
                        if componentOf[next] == nil { componentOf[next] = componentCount; queue.append(next) }
                    }
                }
                componentCount += 1
            }
        }

        func ray(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Int? {
            guard aisleReach >= 1 else { return nil }
            return (1...aisleReach).first { !isWalkable(x + dx * $0, y + dy * $0) }
        }
        var vertical: [GridPoint: Bool] = [:]
        var width: [GridPoint: Int] = [:]
        for y in 0..<rows {
            for x in 0..<cols where isWalkable(x, y) {
                let l = ray(x, y, -1, 0), r = ray(x, y, 1, 0), u = ray(x, y, 0, -1), d = ray(x, y, 0, 1)
                let lr = l != nil && r != nil && (blocked.contains(GridPoint(x: x - l!, y: y)) || blocked.contains(GridPoint(x: x + r!, y: y)))
                let ud = u != nil && d != nil && (blocked.contains(GridPoint(x: x, y: y - u!)) || blocked.contains(GridPoint(x: x, y: y + d!)))
                let isV: Bool
                if lr && !ud { isV = true } else if ud && !lr { isV = false } else if lr && ud { isV = l! + r! <= u! + d! } else { continue }
                let cell = GridPoint(x: x, y: y)
                vertical[cell] = isV
                width[cell] = isV ? l! + r! - 1 : u! + d! - 1
            }
        }

        var seen: Set<GridPoint> = []
        var result: [Segment] = []
        var labels: [GridPoint: Int] = [:]
        for y in 0..<rows {
            for x in 0..<cols {
                let start = GridPoint(x: x, y: y)
                guard let isV = vertical[start], !seen.contains(start) else { continue }
                var members = [start]
                seen.insert(start)
                var head = 0
                while head < members.count {
                    let cell = members[head]
                    head += 1
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let next = GridPoint(x: cell.x + dx, y: cell.y + dy)
                        if vertical[next] == isV, !seen.contains(next) { seen.insert(next); members.append(next) }
                    }
                }
                let sorted = members.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
                var runs: [Run] = []
                for cell in sorted {
                    if let last = runs.last, last.y == cell.y, last.x1 == cell.x - 1 {
                        runs[runs.count - 1] = Run(y: last.y, x0: last.x0, x1: cell.x)
                    } else {
                        runs.append(Run(y: cell.y, x0: cell.x, x1: cell.x))
                    }
                }
                let widths = members.compactMap { width[$0] }
                result.append(Segment(
                    id: "\(isV ? "V" : "H")\(x)_\(y)", isVertical: isV, cellCount: members.count,
                    minWidth: widths.min() ?? 0, maxWidth: widths.max() ?? 0,
                    componentID: "k\(componentOf[start] ?? 0)", runs: runs
                ))
                for cell in members { labels[cell] = result.count }
            }
        }
        segments = result
        labelByCell = labels
    }

    /// Id des Gangs, der die Zelle des Punktes (Meter) enthaelt, sonst `nil` (`aisle_at` der Referenz).
    public func aisleID(atX x: Double, y: Double) -> String? {
        let label = label(atX: x, y: y)
        return label > 0 ? segments[label - 1].id : nil
    }

    /// Ganzzahl-Label fuer die Navigation: 1-basierter Index in `segments` (Zeilenreihenfolge), 0 ausserhalb von Gaengen
    /// (offene Flaeche, Regal, ausserhalb des Gitters, nicht endlich). Gilt nur fuer ein Layout; nicht ueber Layouts hinweg stabil.
    public func label(atX x: Double, y: Double) -> Int {
        guard x.isFinite, y.isFinite, abs(x) < 1e9, abs(y) < 1e9 else { return 0 }
        return labelByCell[GridPoint(x: Int(x.rounded(.down)), y: Int(y.rounded(.down)))] ?? 0
    }

    /// Lookup fuer `NavigationSessionCore` (`NavigationAisleLookup`): Kartenpunkt in Metern, 1 Einheit = 1 Zelle.
    public var lookup: NavigationAisleLookup {
        { [self] point in label(atX: Double(point.x), y: Double(point.y)) }
    }
}
