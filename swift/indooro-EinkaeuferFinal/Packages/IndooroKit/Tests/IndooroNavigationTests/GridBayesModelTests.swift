import IndooroModels
import XCTest
@testable import IndooroNavigation

final class GridBayesModelTests: XCTestCase {
    func testCellsAreRowMajorAndNeighboursOrdered() throws {
        // 3 x 2 grid with the cell (1, 0) blocked
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid([".#.", "..."]), beacons: [("B", 0.5, 1.5)])
        XCTAssertEqual(zip(model.cellX, model.cellY).map { "\($0.0),\($0.1)" }, ["0,0", "2,0", "0,1", "1,1", "2,1"])
        // neighbours: +x, -x, +y, -y; -1 when blocked or outside
        XCTAssertEqual(Array(model.neighbours[0..<4]), [-1, -1, 2, -1])      // (0,0): +x blocked, -x outside, +y (0,1), -y outside
        XCTAssertEqual(Array(model.neighbours[4..<8]), [-1, -1, 4, -1])      // (2,0)
        XCTAssertEqual(Array(model.neighbours[12..<16]), [4, 2, -1, -1])     // (1,1): +x (2,1), -x (0,1), +y outside, -y blocked
        XCTAssertEqual(model.centreX[1], 2.5)
        XCTAssertEqual(model.centreY[2], 1.5)
    }

    func testBeaconsAreSortedByNameAndOutsideBeaconsIgnored() throws {
        let model = try GridBayesFixtures.model(
            GridBayesFixtures.freeGrid(6, 3),
            beacons: [("B2", 5.5, 1.5), ("B1", 0.5, 1.5), ("OUT", 9.5, 1.5), ("NEG", -0.5, 1.0), ("B1", 3.5, 1.5)]
        )
        XCTAssertEqual(model.beacons.map(\.name), ["B1", "B2"])
        XCTAssertEqual(model.beacons[0].x, 0.5, "the first of two equal names is kept")
        XCTAssertEqual(model.beaconIndex["B2"], 1)
        XCTAssertNil(model.beaconIndex["OUT"])
    }

    func testFreeLineOfSightExpectedRSSI() throws {
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(12, 3), beacons: [("B", 0.5, 1.5)])
        let cell = GridBayesFixtures.cellIndex(model, x: 10, y: 1)   // 10 m away
        XCTAssertEqual(model.mu[cell], -88.0, accuracy: 0.01)
        XCTAssertEqual(model.crossings[cell], 0)
    }

    func testOneShelfBetweenBeaconAndCell() throws {
        // element 7 ("H") in cell (3, 1); the cell (6, 1) is 6 m from the beacon
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(["........", "...H....", "........"]), beacons: [("B", 0.5, 1.5)])
        let cell = GridBayesFixtures.cellIndex(model, x: 6, y: 1)
        XCTAssertEqual(model.crossings[cell], 1)
        XCTAssertEqual(model.mu[cell], -85.90, accuracy: 0.01)
        // the same element crossed along many samples counts once
        let beyond = GridBayesFixtures.cellIndex(model, x: 7, y: 1)
        XCTAssertEqual(model.crossings[beyond], 1)
    }

    func testNineElementsAreCappedAt24Decibels() throws {
        var row = ["."]
        for index in 0..<9 { row.append(String(UnicodeScalar(UInt8(65 + index)))); row.append(".") }
        row.append("..")
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid([row.joined()]), beacons: [("B", 0.5, 0.5)])
        let last = model.cellCount - 1
        XCTAssertEqual(model.crossings[last], 9)
        let free = -65 - 23 * log10(model.centreX[last] - 0.5)
        XCTAssertEqual(model.mu[last], free - 24, accuracy: 1e-9, "shelf loss = min(24, 3 * 9) = 24")
    }

    func testShelfLossOffDisablesCrossings() throws {
        var profile = StoreRadioProfile()
        profile.shelfLossDBPerElement = 0
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(["........", "...H....", "........"]), beacons: [("B", 0.5, 1.5)], profile: profile)
        let cell = GridBayesFixtures.cellIndex(model, x: 6, y: 1)
        XCTAssertEqual(model.crossings[cell], 0)
        XCTAssertEqual(model.mu[cell], -65 - 23 * log10(6.0), accuracy: 1e-9)
    }

    func testBeaconOnAShelfCountsItsOwnElement() throws {
        // the beacon sits at the centre of the shelf cell (3, 1): samples near it land in the shelf (prototype behaviour)
        let model = try GridBayesFixtures.model(GridBayesFixtures.grid(["........", "...H....", "........"]), beacons: [("B", 3.5, 1.5)])
        let cell = GridBayesFixtures.cellIndex(model, x: 6, y: 1)
        XCTAssertEqual(model.crossings[cell], 1)
    }

    func testNearFieldClampAndPerBeaconOffset() throws {
        var profile = StoreRadioProfile()
        profile.perBeaconOffsetDB = ["B": 4]
        let model = try GridBayesFixtures.model(GridBayesFixtures.freeGrid(4, 1), beacons: [("B", 0.5, 0.5)], profile: profile)
        // the beacon is at the centre of cell 0: d = 0 is clamped to 0.3 m
        XCTAssertEqual(model.mu[0], -65 - 23 * log10(0.3) + 4, accuracy: 1e-9)
    }

    func testModelBuildErrors() {
        XCTAssertThrowsError(try GridBayesFixtures.model(GridBayesFixtures.grid(["##", "##"]), beacons: [("B", 0.5, 0.5)])) {
            XCTAssertEqual($0 as? GridBayesModel.BuildError, .noWalkableCells)
        }
        XCTAssertThrowsError(try GridBayesModel(
            grid: GridBayesFixtures.freeGrid(3, 3), beacons: [.init(name: "B", x: 9, y: 9, referenceRSSIDBm: -65)],
            profile: StoreRadioProfile(), requireBeacons: true
        )) { XCTAssertEqual($0 as? GridBayesModel.BuildError, .noBeacons) }
    }

    func testMuAndCrossingsEqualTheVectorsWithinTolerance() throws {
        var worst = 0.0
        for name in try GridBayesFixtures.vectorNames() where name != "logphi-table" {
            let vector = try GridBayesFixtures.loadVector(name)
            let (_, model) = try GridBayesFixtures.estimator(vector: vector)
            let mu = try XCTUnwrap(vector["mu"] as? [[Any]]), crossings = try XCTUnwrap(vector["crossings"] as? [[Any]])
            XCTAssertEqual(mu.count, model.beacons.count, name)
            for j in 0..<model.beacons.count {
                for i in 0..<model.cellCount {
                    let want = (mu[j][i] as? NSNumber)?.doubleValue ?? .nan
                    worst = max(worst, abs(model.mu[j * model.cellCount + i] - want))
                    XCTAssertEqual(model.mu[j * model.cellCount + i], want, accuracy: 1e-9, "\(name) mu[\(j)][\(i)]")
                    XCTAssertEqual(Int(model.crossings[j * model.cellCount + i]), (crossings[j][i] as? NSNumber)?.intValue, "\(name) crossings[\(j)][\(i)]")
                }
            }
        }
        print("GRIDBAYES max |mu - vector| = \(worst) dB")
    }

    func testCacheReusesAndInvalidatesOnAChangedBeaconPosition() throws {
        let cache = GridBayesModelCache(capacity: 4)
        let grid = GridBayesFixtures.freeGrid(8, 4)
        let profile = StoreRadioProfile()
        let a = [GridBayesModel.Beacon(name: "B1", x: 1.5, y: 1.5, referenceRSSIDBm: -65)]
        let first = try cache.model(grid: grid, beacons: a, profile: profile)
        let second = try cache.model(grid: grid, beacons: a, profile: profile)
        XCTAssertTrue(first === second)
        XCTAssertEqual(cache.buildCount, 1)
        let moved = [GridBayesModel.Beacon(name: "B1", x: 2.5, y: 1.5, referenceRSSIDBm: -65)]
        let third = try cache.model(grid: grid, beacons: moved, profile: profile)
        XCTAssertFalse(third === first)
        XCTAssertEqual(cache.buildCount, 2)
        let otherReference = [GridBayesModel.Beacon(name: "B1", x: 1.5, y: 1.5, referenceRSSIDBm: -60)]
        XCTAssertFalse(try cache.model(grid: grid, beacons: otherReference, profile: profile) === first)
        var shelfy = profile
        shelfy.shelfLossDBPerElement = 5
        XCTAssertFalse(try cache.model(grid: grid, beacons: a, profile: shelfy) === first)
        let changedGrid = GridBayesFixtures.grid(["........", "..#.....", "........", "........"])
        XCTAssertFalse(try cache.model(grid: changedGrid, beacons: a, profile: profile) === first)
    }

    // MARK: Grid derivation from a layout

    func testGridFromLayoutBlocksShelvesAndNotBeacons() throws {
        let layout = try GridBayesFixtures.layout(
            width: 12, height: 8, shelves: [(2, 2, 4, 1), (6, 2, 4, 1)], beacons: [("B1", 0.5, 3.5)]
        )
        let grid = GridBayesGrid(layout: layout)
        XCTAssertEqual(grid.width, 12)
        XCTAssertTrue(grid.isBlocked(cx: 2, cy: 2))
        XCTAssertTrue(grid.isBlocked(cx: 9, cy: 2))
        XCTAssertFalse(grid.isBlocked(cx: 10, cy: 2))
        XCTAssertFalse(grid.isBlocked(cx: 0, cy: 3))
        XCTAssertEqual(grid.blockedElementID[2 * 12 + 3], 0)
        XCTAssertEqual(grid.blockedElementID[2 * 12 + 7], 1)
        XCTAssertEqual(grid.blockedElementID[0], -1)
        XCTAssertTrue(grid.isBlocked(cx: -1, cy: 0))
    }

    /// Aisle labels follow `spatial/vectors/aisles.json` (the spatial model reference); cases with a layout boundary or
    /// documented iOS divergences are not compared.
    func testAisleSegmentationMatchesTheSpatialVectors() throws {
        var url = URL(fileURLWithPath: #filePath)
        var directory: URL?
        for _ in 0..<12 {
            url.deleteLastPathComponent()
            let candidate = url.appendingPathComponent("spatial/vectors/aisles.json")
            if FileManager.default.fileExists(atPath: candidate.path) { directory = candidate; break }
        }
        guard let file = directory else { throw XCTSkip("spatial/vectors/aisles.json not found") }
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var compared = 0
        for entry in try XCTUnwrap(root["cases"] as? [[String: Any]]) {
            let id = try XCTUnwrap(entry["id"] as? String)
            guard let layout = entry["layout"] as? [String: Any], layout["boundary"] == nil,
                  let expected = entry["expected"] as? [String: Any], let aisles = expected["aisles"] as? [[String: Any]],
                  let size = layout["gridSize"] as? [String: Any],
                  let width = (size["width"] as? NSNumber)?.intValue, let height = (size["height"] as? NSNumber)?.intValue else { continue }
            var elements = try XCTUnwrap(layout["elements"] as? [[String: Any]])
            for index in elements.indices { elements[index]["id"] = index }
            let decoded = try JSONDecoder().decode([LayoutElement].self, from: JSONSerialization.data(withJSONObject: elements))
            let grid = GridBayesGrid(gridWidth: width, gridHeight: height, elements: decoded)
            XCTAssertEqual(grid.aisleIDs, aisles.compactMap { $0["id"] as? String }, "\(id): aisle ids")
            for (label, aisle) in aisles.enumerated() {
                var cells = Set<Int>()
                for run in aisle["runs"] as? [[Int]] ?? [] { for x in run[1]...run[2] { cells.insert(run[0] * width + x) } }
                let actual = Set(grid.aisleLabel.enumerated().filter { $0.element == label + 1 }.map(\.offset))
                XCTAssertEqual(actual, cells, "\(id): cells of aisle \(label + 1)")
            }
            XCTAssertEqual(grid.aisleLabel.filter { $0 > 0 }.count, aisles.reduce(0) { $0 + ($1["cellCount"] as? Int ?? 0) }, "\(id): labelled cells")
            compared += 1
        }
        XCTAssertGreaterThanOrEqual(compared, 6)
    }
}
