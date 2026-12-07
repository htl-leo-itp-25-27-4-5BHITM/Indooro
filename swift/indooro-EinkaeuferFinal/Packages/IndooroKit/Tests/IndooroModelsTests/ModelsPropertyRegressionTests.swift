import Foundation
import IndooroPropertyKit
import XCTest

/// Replays the Models-owned entries (`P1`, `G1`, `P5`) of `IndooroNavigationTests/Resources/property-regressions.json`.
/// The file is read through the source path because the Models test bundle does not carry it; see
/// `PropertyRegressionTests` in `IndooroNavigationTests` for the format.
final class ModelsPropertyRegressionTests: XCTestCase {
    private struct Entry: Decodable {
        let property: String
        let seed: UInt64
        let status: String
        let expect: String?
    }

    func testModelsOwnedEntriesReplay() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("IndooroNavigationTests/Resources/property-regressions.json")
        let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
        let fixtures = try LayoutDecodingProperties.fixtures()
        for entry in entries {
            let failure: PropertyFailure?
            switch entry.property {
            case "P1": failure = UUIDNormalizerProperties.p1(environment: PropertyEnvironment(seed: entry.seed))
            case "G1": failure = PortableSIMDProperties.g1(environment: PropertyEnvironment(seed: entry.seed))
            case "P5": failure = LayoutDecodingProperties.p5(fixtures: fixtures, environment: PropertyEnvironment(seed: entry.seed))
            default: continue
            }
            XCTAssertEqual(failure != nil, entry.expect == "fail", "\(entry.property) seed \(entry.seed): \(String(describing: failure))")
        }
    }
}
