import Foundation
import IndooroModels
import XCTest
@testable import IndooroNavigation

/// Helpers of the grid Bayes tests: ASCII grids, vector loading, estimator builders. All numbers are SIMULATED.
enum GridBayesFixtures {
    /// Rows of characters: `.` free, `#` blocked (element id 99), `A` ... `Z` blocked with element id 0 ... 25.
    static func grid(_ rows: [String]) -> GridBayesGrid {
        let height = rows.count, width = rows.first?.count ?? 0
        var blocked: [Bool] = [], owner: [Int] = []
        for row in rows {
            precondition(row.count == width)
            for character in row {
                switch character {
                case ".": blocked.append(false); owner.append(-1)
                case "#": blocked.append(true); owner.append(99)
                default:
                    blocked.append(true)
                    owner.append(Int(character.asciiValue ?? 65) - 65)
                }
            }
        }
        let aisles = GridBayesGrid.aisles(blocked: blocked, width: width, height: height, reach: 3)
        return GridBayesGrid(width: width, height: height, blocked: blocked, blockedElementID: owner, aisleLabel: aisles.labels, aisleIDs: aisles.ids)
    }

    static func freeGrid(_ width: Int, _ height: Int) -> GridBayesGrid {
        grid(Array(repeating: String(repeating: ".", count: width), count: height))
    }

    static func model(
        _ grid: GridBayesGrid,
        beacons: [(String, Double, Double)],
        profile: StoreRadioProfile = StoreRadioProfile()
    ) throws -> GridBayesModel {
        try GridBayesModel(
            grid: grid,
            beacons: beacons.map { GridBayesModel.Beacon(name: $0.0, x: $0.1, y: $0.2, referenceRSSIDBm: profile.referenceRSSIDBm) },
            profile: profile
        )
    }

    /// Configuration of the vectors and spec examples: offsets -12 ... 12 step 3.
    static func vectorConfig() -> GridBayesConfig {
        var config = GridBayesConfig()
        config.offsetsDB = stride(from: -12.0, through: 12.0, by: 3.0).map { $0 }
        return config
    }

    static func cellIndex(_ model: GridBayesModel, x: Int, y: Int) -> Int {
        zip(model.cellX, model.cellY).enumerated().first { $0.element.0 == x && $0.element.1 == y }!.offset
    }

    /// Belief with all mass in one cell (spread evenly over the offsets).
    static func pointMass(_ estimator: GridBayesEstimator, cell: Int) -> [Double] {
        var values = [Double](repeating: 0, count: estimator.offsetCount * estimator.cellCount)
        for slice in 0..<estimator.offsetCount { values[slice * estimator.cellCount + cell] = 1.0 / Double(estimator.offsetCount) }
        return values
    }

    /// Model RSSI at a cell for every beacon (noise-free observation), by name.
    static func observation(_ model: GridBayesModel, cell: Int, offset: Double = 0) -> [String: Double] {
        var result: [String: Double] = [:]
        for (j, beacon) in model.beacons.enumerated() { result[beacon.name] = model.mu[j * model.cellCount + cell] + offset }
        return result
    }

    static func vectorsDirectory() throws -> URL {
        guard let url = Bundle.module.url(forResource: "gridbayes-vectors", withExtension: nil, subdirectory: "Resources") else {
            throw XCTSkip("gridbayes-vectors resources missing")
        }
        return url
    }

    static func loadVector(_ name: String) throws -> [String: Any] {
        let data = try Data(contentsOf: try vectorsDirectory().appendingPathComponent("\(name).json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    static func vectorNames() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: try vectorsDirectory().path)
            .filter { $0.hasSuffix(".json") }.map { String($0.dropLast(5)) }.sorted()
    }

    static func doubles(_ value: Any?) -> [Double] {
        (value as? [Any] ?? []).map { ($0 as? NSNumber)?.doubleValue ?? .nan }
    }

    static func ints(_ value: Any?) -> [Int] {
        (value as? [Any] ?? []).map { ($0 as? NSNumber)?.intValue ?? -1 }
    }

    /// Estimator built only from the arrays of a vector (not from the spatial model).
    static func estimator(vector: [String: Any]) throws -> (estimator: GridBayesEstimator, model: GridBayesModel) {
        let grid = try XCTUnwrap(vector["grid"] as? [String: Any])
        let width = try XCTUnwrap(grid["width"] as? Int), height = try XCTUnwrap(grid["height"] as? Int)
        let parameters = try XCTUnwrap(vector["parameters"] as? [String: Any])
        var profile = StoreRadioProfile()
        profile.referenceRSSIDBm = try XCTUnwrap(parameters["p1m"] as? Double)
        profile.pathLossExponent = try XCTUnwrap(parameters["n"] as? Double)
        profile.shelfLossDBPerElement = try XCTUnwrap(parameters["shelf_loss_db"] as? Double)
        profile.maxShelfLossDB = try XCTUnwrap(parameters["max_shelf_loss_db"] as? Double)
        var config = GridBayesConfig()
        config.offsetsDB = doubles(parameters["offsets"])
        config.sigmaDB = try XCTUnwrap(parameters["sigma_db"] as? Double)
        config.missWeight = try XCTUnwrap(parameters["miss_weight"] as? Double)
        config.detectionThresholdDBm = try XCTUnwrap(parameters["threshold_dbm"] as? Double)
        config.missSigmaDB = try XCTUnwrap(parameters["miss_sigma_db"] as? Double)
        config.walkingSpeedMps = try XCTUnwrap(parameters["speed_mps"] as? Double)
        config.floorProbability = try XCTUnwrap(parameters["floor_prob"] as? Double)
        config.offsetDiffusion = try XCTUnwrap(parameters["offset_diffusion"] as? Double)
        config.confidenceRadiusMeters = try XCTUnwrap(parameters["conf_radius"] as? Double)
        config.nearFieldMeters = try XCTUnwrap(parameters["d0"] as? Double)
        let blocked = ints(grid["blocked"]).map { $0 != 0 }
        let built = GridBayesGrid(
            width: width, height: height, blocked: blocked, blockedElementID: ints(grid["blockedElementId"]),
            aisleLabel: ints(grid["aisleLabel"])
        )
        let beacons = (vector["beacons"] as? [[String: Any]] ?? []).map {
            GridBayesModel.Beacon(
                name: $0["name"] as? String ?? "", x: ($0["x"] as? NSNumber)?.doubleValue ?? 0,
                y: ($0["y"] as? NSNumber)?.doubleValue ?? 0, referenceRSSIDBm: profile.referenceRSSIDBm
            )
        }
        let model = try GridBayesModel(grid: built, beacons: beacons, profile: profile, config: config)
        return (GridBayesEstimator(model: model, config: config, profile: profile), model)
    }

    /// A small layout as `LayoutData` (shelf elements and beacons) for tests of the strategy adapter.
    static func layout(width: Int, height: Int, shelves: [(Double, Double, Double, Double)], beacons: [(String, Double, Double)]) throws -> LayoutData {
        var elements: [[String: Any]] = []
        var id = 1
        for shelf in shelves {
            elements.append(["id": id, "type": "shelf", "x": shelf.0, "y": shelf.1, "width": shelf.2, "height": shelf.3])
            id += 1
        }
        for beacon in beacons {
            elements.append(["id": id, "type": "beacon", "beaconId": beacon.0, "x": beacon.1, "y": beacon.2])
            id += 1
        }
        let root: [String: Any] = ["shopName": "gb-test", "gridSize": ["width": width, "height": height], "elements": elements]
        return try JSONDecoder().decode(LayoutData.self, from: JSONSerialization.data(withJSONObject: root))
    }
}
