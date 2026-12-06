import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

/// Zugangszelle eines Ziel-Elements (Regal usw.) nach dem Raummodell `spatial-store-model`
/// (Requirement "Target elements and shelf access cells"; Referenz `spatial/reference/spatial_model.py`).
public struct ShelfAccessCell: Equatable, Sendable {
    /// Index des Elements im Eingabe-Array.
    public let elementIndex: Int
    public let elementID: Int64
    /// Zugangszelle (Spalte, Zeile); `nil`, wenn das Element keine begehbare Nachbarzelle hat.
    public let cell: (x: Int, y: Int)?
    /// Anzahl der bevorzugten Zellen.
    public let candidateCount: Int
    /// Ein Ring-Feld liegt in einer Komponente mit Eingangszelle.
    public let reachable: Bool

    /// Knoten-ID im Graphen von `IndoorGraphBuilder.fromLayout` (`y * gridWidth + x`).
    public let nodeID: Int?
    /// Mittelpunkt der Zugangszelle in Kartenkoordinaten; das Ziel der Route (der Regalmittelpunkt bleibt der Kartenpunkt).
    public let mapPoint: SIMD2<Float>?

    public static func == (lhs: ShelfAccessCell, rhs: ShelfAccessCell) -> Bool {
        lhs.elementIndex == rhs.elementIndex && lhs.elementID == rhs.elementID && lhs.cell?.x == rhs.cell?.x
            && lhs.cell?.y == rhs.cell?.y && lhs.candidateCount == rhs.candidateCount && lhs.reachable == rhs.reachable
    }
}

/// Die Zugangszellen aller Ziel-Elemente eines Layouts, abgeleitet mit denselben blockierenden Zellen wie der
/// Routing-Graph des Clients. Reine Funktion von Gitter und Elementen (unabhaengig von der Reihenfolge der Knoten).
/// Nicht Teil dieser Ableitung (Abweichungen des iOS-Graphen, siehe `spatial/DIVERGENCES.md`): das optionale `boundary`
/// des Layouts und das Nicht-Blockieren von `poi`. Elemente ohne nutzbare Geometrie (`IndoorGraphBuilder.hasUsableGeometry`)
/// blockieren nichts, sind kein Ziel und kein Eingang.
public struct ShelfAccessCells: Sendable {
    public let targets: [ShelfAccessCell]
    private let byElementID: [Int64: ShelfAccessCell]

    /// `entranceSnapMaxMeters`: Standardwert des Raummodells (2.0 m).
    public init(gridWidth: Int, gridHeight: Int, elements: [LayoutElement], entranceSnapMaxMeters: Double = 2.0) {
        let cols = IndoorGraphBuilder.clampedGridDimension(gridWidth)
        let rows = IndoorGraphBuilder.clampedGridDimension(gridHeight)
        var footprints: [Int: Set<GridPoint>] = [:]
        var blocked: Set<GridPoint> = []
        for (index, element) in elements.enumerated() where Self.blocks(element) {
            let cells = IndoorGraphBuilder.footprintCells(of: element, gridWidth: cols, gridHeight: rows)
            footprints[index] = cells
            blocked.formUnion(cells)
        }

        var walkable: Set<GridPoint> = []
        for y in 0..<max(rows, 0) {
            for x in 0..<max(cols, 0) where !blocked.contains(GridPoint(x: x, y: y)) {
                walkable.insert(GridPoint(x: x, y: y))
            }
        }

        // 4-zusammenhaengende Komponenten.
        var componentOf: [GridPoint: Int] = [:]
        var componentCount = 0
        for y in 0..<max(rows, 0) {
            for x in 0..<max(cols, 0) {
                let start = GridPoint(x: x, y: y)
                guard walkable.contains(start), componentOf[start] == nil else { continue }
                componentOf[start] = componentCount
                var queue = [start]
                var head = 0
                while head < queue.count {
                    let current = queue[head]
                    head += 1
                    for next in Self.neighbours(of: current) where walkable.contains(next) && componentOf[next] == nil {
                        componentOf[next] = componentCount
                        queue.append(next)
                    }
                }
                componentCount += 1
            }
        }

        // Eingangszellen: naechste begehbare Zelle innerhalb des Fangradius.
        var entranceComponents: Set<Int> = []
        for element in elements where element.type == "entrance" && IndoorGraphBuilder.hasUsableGeometry(element) {
            let px = element.x + (element.width ?? 1) / 2
            let py = element.y + (element.height ?? 1) / 2
            var best: (distance: Double, id: Int, cell: GridPoint)?
            for cell in walkable {
                let distance = hypot(Double(cell.x) + 0.5 - px, Double(cell.y) + 0.5 - py)
                let id = cell.y * cols + cell.x
                if let current = best, (distance, id) >= (current.distance, current.id) { continue }
                best = (distance, id, cell)
            }
            if let best, best.distance <= entranceSnapMaxMeters + 1e-9, let component = componentOf[best.cell] {
                entranceComponents.insert(component)
            }
        }

        var result: [ShelfAccessCell] = []
        for (index, element) in elements.enumerated() {
            guard let footprint = footprints[index], Self.isTarget(element) else { continue }
            result.append(Self.access(
                index: index, element: element, footprint: footprint, walkable: walkable, cols: cols,
                componentOf: componentOf, entranceComponents: entranceComponents
            ))
        }
        targets = result
        byElementID = Dictionary(result.map { ($0.elementID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Zugangszelle eines Elements ueber seine `id`; `nil`, wenn das Element kein Ziel ist.
    public func access(forElementID id: Int64) -> ShelfAccessCell? {
        byElementID[id]
    }

    /// Knoten der Zugangszelle (`IndoorGraph` aus `IndoorGraphBuilder.fromLayout` mit demselben Gitter).
    public func accessNode(forElementID id: Int64) -> Int? {
        byElementID[id]?.nodeID
    }

    /// Kartenpunkt (Mittelpunkt) der Zugangszelle; das Routenziel einer Haltestelle am Regal.
    public func accessPoint(forElementID id: Int64) -> SIMD2<Float>? {
        byElementID[id]?.mapPoint
    }

    /// Ziel-Elemente ohne Zugangszelle (nicht erreichbar); die Haltestelle erscheint in `unreachableShelves`-Listen.
    public var unreachableElementIDs: [Int64] {
        targets.filter { $0.cell == nil }.map(\.elementID)
    }

    // MARK: - Intern

    private static func blocks(_ element: LayoutElement) -> Bool {
        element.type != "beacon" && element.type != "entrance" && !element.isAnchor
            && IndoorGraphBuilder.hasUsableGeometry(element)
    }

    private static func isTarget(_ element: LayoutElement) -> Bool {
        if element.type == "shelf" { return true }
        guard element.type != "wall" else { return false }
        let head = (element.category ?? "").split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
        return !head.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func neighbours(of cell: GridPoint) -> [GridPoint] {
        [GridPoint(x: cell.x + 1, y: cell.y), GridPoint(x: cell.x - 1, y: cell.y),
         GridPoint(x: cell.x, y: cell.y + 1), GridPoint(x: cell.x, y: cell.y - 1)]
    }

    /// Versatz von der Ring-Zelle zurueck zum Footprint je Seite (0 oben, 1 rechts, 2 unten, 3 links).
    private static let sideStep: [Int: (dx: Int, dy: Int)] = [0: (0, 1), 1: (-1, 0), 2: (0, -1), 3: (1, 0)]

    private static func sideCells(_ side: Int, footprint: Set<GridPoint>, pool: Set<GridPoint>) -> Set<GridPoint> {
        guard let step = sideStep[side] else { return [] }
        return pool.filter { footprint.contains(GridPoint(x: $0.x + step.dx, y: $0.y + step.dy)) }
    }

    private static func access(
        index: Int,
        element: LayoutElement,
        footprint: Set<GridPoint>,
        walkable: Set<GridPoint>,
        cols: Int,
        componentOf: [GridPoint: Int],
        entranceComponents: Set<Int>
    ) -> ShelfAccessCell {
        var ring: Set<GridPoint> = []
        for cell in footprint {
            for next in neighbours(of: cell) where walkable.contains(next) && !footprint.contains(next) {
                ring.insert(next)
            }
        }
        let inEntrance = ring.filter { componentOf[$0].map(entranceComponents.contains) ?? false }
        let reachable = !inEntrance.isEmpty
        let pool = reachable ? inEntrance : ring

        var preferred: Set<GridPoint> = []
        if !pool.isEmpty {
            if let angle = element.accessAngle, angle.isFinite {
                var wrapped = angle.truncatingRemainder(dividingBy: 360)
                if wrapped < 0 { wrapped += 360 }
                let side = Int(floor(wrapped / 90 + 0.5)) % 4
                preferred = sideCells(side, footprint: footprint, pool: pool)
            }
            if preferred.isEmpty {
                let xs = footprint.map(\.x)
                let ys = footprint.map(\.y)
                let width = (xs.max() ?? 0) - (xs.min() ?? 0) + 1
                let height = (ys.max() ?? 0) - (ys.min() ?? 0) + 1
                var sides = width >= height ? [0, 2] : [1, 3]
                if width == height { sides = [0, 1, 2, 3] }
                for side in sides {
                    preferred.formUnion(sideCells(side, footprint: footprint, pool: pool))
                }
            }
            if preferred.isEmpty { preferred = pool }
        }

        var best: GridPoint?
        if !preferred.isEmpty {
            let cx = element.x + (element.width ?? 1) / 2
            let cy = element.y + (element.height ?? 1) / 2
            best = preferred.min { lhs, rhs in
                let dl = hypot(Double(lhs.x) + 0.5 - cx, Double(lhs.y) + 0.5 - cy)
                let dr = hypot(Double(rhs.x) + 0.5 - cx, Double(rhs.y) + 0.5 - cy)
                if dl != dr { return dl < dr }
                return lhs.y * cols + lhs.x < rhs.y * cols + rhs.x
            }
        }
        return ShelfAccessCell(
            elementIndex: index,
            elementID: element.id,
            cell: best.map { (x: $0.x, y: $0.y) },
            candidateCount: preferred.count,
            reachable: reachable,
            nodeID: best.map { $0.y * cols + $0.x },
            mapPoint: best.map { SIMD2<Float>(Float($0.x) + 0.5, Float($0.y) + 0.5) }
        )
    }
}
