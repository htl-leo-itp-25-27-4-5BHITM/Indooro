import Foundation
import IndooroModels

/// Cell grid of a store for the grid Bayes estimator: 1 cell = 1 m, cell `(cx, cy)` has the centre `(cx + 0.5, cy + 0.5)`,
/// arrays are row-major (`cy * width + cx`). The arrays are the interface of `spatial-store-model`
/// (`blockedRows`, element index per blocked cell, aisle segments); the test vectors build the grid from arrays and
/// do not depend on the derivation below.
public struct GridBayesGrid: Hashable, Sendable {
    public let width: Int
    public let height: Int
    public let blocked: [Bool]
    /// Index of the layout element that blocks the cell, -1 when none (the highest index wins an overlap).
    public let blockedElementID: [Int]
    /// 0 = no aisle, `k` = k-th aisle in discovery order (row-major first cell), see `aisleIDs`.
    public let aisleLabel: [Int]
    /// Stable aisle ids of the spatial model (`V<x>_<y>`, `H<x>_<y>`); `aisleIDs[label - 1]`.
    public let aisleIDs: [String]

    public init(width: Int, height: Int, blocked: [Bool], blockedElementID: [Int], aisleLabel: [Int], aisleIDs: [String] = []) {
        precondition(width >= 0 && height >= 0)
        precondition(blocked.count == width * height && blockedElementID.count == width * height && aisleLabel.count == width * height)
        self.width = width
        self.height = height
        self.blocked = blocked
        self.blockedElementID = blockedElementID
        self.aisleLabel = aisleLabel
        let labelCount = (aisleLabel.max() ?? 0)
        self.aisleIDs = aisleIDs.count >= labelCount ? aisleIDs : aisleIDs + (aisleIDs.count..<labelCount).map { "A\($0 + 1)" }
    }

    /// Grid of a layout: blocking rule of the iOS graph (`IndoorGraphBuilder.footprintCells`), aisle segments of the
    /// spatial model (`aisleReach` 3, no layout `boundary`; see `spatial/DIVERGENCES.md`).
    public init(gridWidth: Int, gridHeight: Int, elements: [LayoutElement], aisleReach: Int = 3) {
        let width = max(0, gridWidth), height = max(0, gridHeight)
        var blocked = [Bool](repeating: false, count: width * height)
        var owner = [Int](repeating: -1, count: width * height)
        for (index, element) in elements.enumerated() {
            for cell in IndoorGraphBuilder.footprintCells(of: element, gridWidth: width, gridHeight: height) {
                blocked[cell.y * width + cell.x] = true
                owner[cell.y * width + cell.x] = index
            }
        }
        let aisles = Self.aisles(blocked: blocked, width: width, height: height, reach: aisleReach)
        self.init(
            width: width, height: height, blocked: blocked, blockedElementID: owner,
            aisleLabel: aisles.labels, aisleIDs: aisles.ids
        )
    }

    public init(layout: LayoutData) {
        self.init(
            gridWidth: Int(layout.gridSize.width.rounded(.down)),
            gridHeight: Int(layout.gridSize.height.rounded(.down)),
            elements: layout.elements
        )
    }

    public func isBlocked(cx: Int, cy: Int) -> Bool {
        cx < 0 || cy < 0 || cx >= width || cy >= height || blocked[cy * width + cx]
    }

    /// Aisle segmentation of the spatial model (`spatial/reference/spatial_model.py` `_aisles`), numbering by the first
    /// row-major cell of each aisle. Every non-walkable cell is blocked by an element here (no layout `boundary`).
    static func aisles(blocked: [Bool], width: Int, height: Int, reach: Int) -> (labels: [Int], ids: [String]) {
        func isBlocked(_ x: Int, _ y: Int) -> Bool { x < 0 || y < 0 || x >= width || y >= height || blocked[y * width + x] }
        func ray(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Int? {
            guard reach >= 1 else { return nil }
            for k in 1...reach where isBlocked(x + dx * k, y + dy * k) { return k }
            return nil
        }
        func blockedByElement(_ x: Int, _ y: Int) -> Bool { x >= 0 && y >= 0 && x < width && y < height && blocked[y * width + x] }

        // 0 = no aisle cell, 1 = vertical ("V"), 2 = horizontal ("H")
        var kind = [Int](repeating: 0, count: width * height)
        for j in 0..<height {
            for i in 0..<width where !blocked[j * width + i] {
                let l = ray(i, j, -1, 0), r = ray(i, j, 1, 0), u = ray(i, j, 0, -1), d = ray(i, j, 0, 1)
                var lr = false, ud = false
                if let l, let r { lr = blockedByElement(i - l, j) || blockedByElement(i + r, j) }
                if let u, let d { ud = blockedByElement(i, j - u) || blockedByElement(i, j + d) }
                if lr && !ud {
                    kind[j * width + i] = 1
                } else if ud && !lr {
                    kind[j * width + i] = 2
                } else if lr && ud, let l, let r, let u, let d {
                    kind[j * width + i] = l + r <= u + d ? 1 : 2
                }
            }
        }

        var labels = [Int](repeating: 0, count: width * height)
        var ids: [String] = []
        for j in 0..<height {
            for i in 0..<width {
                let start = j * width + i
                guard kind[start] != 0, labels[start] == 0 else { continue }
                let k = kind[start]
                ids.append("\(k == 1 ? "V" : "H")\(i)_\(j)")
                let label = ids.count
                labels[start] = label
                var queue = [start]
                var head = 0
                while head < queue.count {
                    let cell = queue[head]
                    head += 1
                    let cx = cell % width, cy = cell / width
                    for (nx, ny) in [(cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)]
                    where nx >= 0 && ny >= 0 && nx < width && ny < height {
                        let next = ny * width + nx
                        if kind[next] == k, labels[next] == 0 {
                            labels[next] = label
                            queue.append(next)
                        }
                    }
                }
            }
        }
        return (labels, ids)
    }
}

/// Immutable tables of one `(grid, beacon set, profile)` combination (design D2, D3). Building them costs
/// `O(B * N * dist / 0.2)`; hosts build the model off the main thread and reuse it through `GridBayesModelCache`.
public final class GridBayesModel: @unchecked Sendable {
    public struct Beacon: Hashable, Sendable {
        public var name: String
        public var x: Double
        public var y: Double
        /// Reference RSSI at 1 m, already selected by `GridBayesReference.select`.
        public var referenceRSSIDBm: Double

        public init(name: String, x: Double, y: Double, referenceRSSIDBm: Double) {
            self.name = name
            self.x = x
            self.y = y
            self.referenceRSSIDBm = referenceRSSIDBm
        }
    }

    public enum BuildError: Error, Equatable, CustomStringConvertible {
        case noWalkableCells
        case noBeacons

        public var description: String {
            switch self {
            case .noWalkableCells: return "grid Bayes model: the layout has no walkable cell"
            case .noBeacons: return "grid Bayes model: no beacon lies inside the grid"
            }
        }
    }

    public let grid: GridBayesGrid
    /// Walkable cells in row-major order: grid index, column, row.
    public let cellGridIndex: [Int]
    public let cellX: [Int]
    public let cellY: [Int]
    /// Cell centres.
    public let centreX: [Double]
    public let centreY: [Double]
    /// `neighbours[4 * i + k]`, k = +x, -x, +y, -y; -1 when blocked or outside the grid.
    public let neighbours: [Int]
    /// Beacons inside the grid, sorted by name.
    public let beacons: [Beacon]
    public let beaconIndex: [String: Int]
    /// Expected RSSI `mu[j * cellCount + i]` (offset hypothesis 0).
    public let mu: [Double]
    /// Distinct blocking elements on the line of sight, `crossings[j * cellCount + i]`.
    public let crossings: [UInt16]
    /// Aisle label per cell and number of labels including 0.
    public let cellLabel: [Int]
    public let labelCount: Int

    public var cellCount: Int { cellX.count }

    /// - Parameters:
    ///   - beacons: candidates in any order; points outside the grid are ignored, equal names keep the first.
    ///   - config: only `nearFieldMeters` is used.
    public init(
        grid: GridBayesGrid,
        beacons candidates: [Beacon],
        profile: StoreRadioProfile,
        config: GridBayesConfig = GridBayesConfig(),
        requireBeacons: Bool = false
    ) throws {
        self.grid = grid

        var gridIndex: [Int] = [], cx: [Int] = [], cy: [Int] = []
        var indexOfGridCell = [Int](repeating: -1, count: grid.width * grid.height)
        for y in 0..<grid.height {
            for x in 0..<grid.width where !grid.blocked[y * grid.width + x] {
                indexOfGridCell[y * grid.width + x] = gridIndex.count
                gridIndex.append(y * grid.width + x)
                cx.append(x)
                cy.append(y)
            }
        }
        guard !gridIndex.isEmpty else { throw BuildError.noWalkableCells }
        cellGridIndex = gridIndex
        cellX = cx
        cellY = cy
        centreX = cx.map { Double($0) + 0.5 }
        centreY = cy.map { Double($0) + 0.5 }
        let n = gridIndex.count

        var nb = [Int](repeating: -1, count: 4 * n)
        let directions = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        for i in 0..<n {
            for (k, direction) in directions.enumerated() {
                let x = cx[i] + direction.0, y = cy[i] + direction.1
                if x >= 0, y >= 0, x < grid.width, y < grid.height { nb[4 * i + k] = indexOfGridCell[y * grid.width + x] }
            }
        }
        neighbours = nb

        var seen = Set<String>()
        var accepted: [Beacon] = []
        for beacon in candidates where beacon.x.isFinite && beacon.y.isFinite
            && beacon.x >= 0 && beacon.y >= 0 && beacon.x < Double(grid.width) && beacon.y < Double(grid.height) {
            if seen.insert(beacon.name).inserted { accepted.append(beacon) }
        }
        accepted.sort { $0.name < $1.name }
        if requireBeacons && accepted.isEmpty { throw BuildError.noBeacons }
        self.beacons = accepted
        var index: [String: Int] = [:]
        for (j, beacon) in accepted.enumerated() { index[beacon.name] = j }
        beaconIndex = index

        var muTable = [Double](repeating: 0, count: accepted.count * n)
        var crossingTable = [UInt16](repeating: 0, count: accepted.count * n)
        let exponent = profile.pathLossExponent
        for (j, beacon) in accepted.enumerated() {
            let offset = profile.perBeaconOffsetDB[beacon.name] ?? 0
            for i in 0..<n {
                let ax = cx[i].asCentre, ay = cy[i].asCentre
                let distance = hypot(ax - beacon.x, ay - beacon.y)
                var value = beacon.referenceRSSIDBm - 10 * exponent * log10(max(distance, config.nearFieldMeters))
                if profile.shelfLossDBPerElement > 0 {
                    let count = Self.crossings(grid: grid, from: (ax, ay), to: (beacon.x, beacon.y), distance: distance)
                    crossingTable[j * n + i] = UInt16(count)
                    value -= min(profile.maxShelfLossDB, profile.shelfLossDBPerElement * Double(count))
                }
                muTable[j * n + i] = value + offset
            }
        }
        mu = muTable
        crossings = crossingTable

        cellLabel = gridIndex.map { grid.aisleLabel[$0] }
        labelCount = (grid.aisleLabel.max() ?? 0) + 1
    }

    /// Number of distinct blocking elements met by the straight line from `a` (cell centre) to `b` (beacon), design D3:
    /// `steps = max(2, trunc(dist / 0.2))`, `t = s / steps` for `s = 1 ..< steps`, point `a + (b - a) * t`.
    static func crossings(grid: GridBayesGrid, from a: (Double, Double), to b: (Double, Double), distance: Double) -> Int {
        let steps = max(2, Int(distance / 0.2))
        var ids: [Int] = []
        for s in 1..<steps {
            let t = Double(s) / Double(steps)
            let px = a.0 + (b.0 - a.0) * t
            let py = a.1 + (b.1 - a.1) * t
            let cx = Int(px.rounded(.down)), cy = Int(py.rounded(.down))
            guard cx >= 0, cx < grid.width, cy >= 0, cy < grid.height else { continue }
            let id = grid.blockedElementID[cy * grid.width + cx]
            if id >= 0, !ids.contains(id) { ids.append(id) }
        }
        return ids.count
    }
}

private extension Int {
    var asCentre: Double { Double(self) + 0.5 }
}

/// Cache of built models by `(grid, beacons, profile, near-field clamp)` (task 2.4); thread-safe.
public final class GridBayesModelCache: @unchecked Sendable {
    public static let shared = GridBayesModelCache()

    private struct Key: Hashable {
        var grid: GridBayesGrid
        var beacons: [GridBayesModel.Beacon]
        var perBeaconOffsets: [String: Double]
        var shelfLoss: Double
        var maxShelfLoss: Double
        var exponent: Double
        var nearField: Double
    }

    private let lock = NSLock()
    private var models: [Key: GridBayesModel] = [:]
    private var order: [Key] = []
    private let capacity: Int
    public private(set) var buildCount = 0

    public init(capacity: Int = 4) {
        self.capacity = max(1, capacity)
    }

    public func model(
        grid: GridBayesGrid,
        beacons: [GridBayesModel.Beacon],
        profile: StoreRadioProfile,
        config: GridBayesConfig = GridBayesConfig()
    ) throws -> GridBayesModel {
        let key = Key(
            grid: grid, beacons: beacons.sorted { $0.name < $1.name }, perBeaconOffsets: profile.perBeaconOffsetDB,
            shelfLoss: profile.shelfLossDBPerElement, maxShelfLoss: profile.maxShelfLossDB,
            exponent: profile.pathLossExponent, nearField: config.nearFieldMeters
        )
        lock.lock()
        if let hit = models[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()
        let built = try GridBayesModel(grid: grid, beacons: beacons, profile: profile, config: config)
        lock.lock()
        defer { lock.unlock() }
        buildCount += 1
        if models[key] == nil { order.append(key) }
        models[key] = built
        while order.count > capacity { models[order.removeFirst()] = nil }
        return built
    }
}
