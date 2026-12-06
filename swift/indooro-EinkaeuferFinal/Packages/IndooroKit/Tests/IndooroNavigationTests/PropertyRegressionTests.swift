import Foundation
import IndooroNavigationTestKit
import XCTest

/// Replays the seeds of `Resources/property-regressions.json` (design D7).
///
/// Entry: `{"property": "<id>", "seed": <UInt64>, "status": "fixed" | "known", "expect": "pass" | "fail", "reason": "..."}`.
/// `expect` defaults to `pass`: a `known` entry whose property characterises today's behaviour passes; a property
/// that is expected to fail would be listed with `"expect": "fail"`. Properties of the Models tests (`P1`, `G1`, `P5`)
/// are replayed by `ModelsPropertyRegressionTests` from the same file.
struct PropertyRegressionEntry: Decodable {
    let property: String
    let seed: UInt64
    let status: String
    let expect: String?
    let reason: String
}

typealias PropertyReplay = (PropertyEnvironment) throws -> PropertyFailure?

enum PropertyRegistry {
    /// Property id -> closure that runs the property with the given environment (the stored seed).
    static let navigation: [String: PropertyReplay] = [
        "P2": { try RecordingParserProperties.p2(environment: $0) },
        "P3": { try RecordingParserProperties.p3(environment: $0) },
        "P4": { RecordingMetadataProperties.p4(environment: $0) },
        "P4.strings": { RecordingMetadataProperties.p4Strings(environment: $0) },
        "P4.combining": { RecordingMetadataProperties.p4Combining(environment: $0) },
        "G2": { SegmentProjectionProperties.g2(environment: $0) },
        "G3": { SegmentProjectionProperties.g3(environment: $0) },
        "G4": { GraphRoutingProperties.g4(environment: $0) },
        "G5": { GraphRoutingProperties.g5(environment: $0) },
        "G6": { try GraphRoutingProperties.g6(environment: $0) },
        "G7": { TourOrderProperties.g7(environment: $0) },
        "F1": { KalmanFilterProperties.f1(environment: $0) },
        "F1.convergence": { KalmanFilterProperties.f1Convergence(environment: $0) },
        "F1.monotone": { KalmanFilterProperties.f1Monotone(environment: $0) },
        "F2": { PoseFusionProperties.f2(environment: $0) },
        "F2.jump": { PoseFusionProperties.jump(environment: $0) },
    ]

    /// Ids that live in `IndooroModelsTests` (replayed there).
    static let modelsOwned: Set<String> = ["P1", "G1", "P5"]

    static func loadCommittedEntries() throws -> [PropertyRegressionEntry] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "property-regressions", withExtension: "json", subdirectory: "Resources"))
        return try JSONDecoder().decode([PropertyRegressionEntry].self, from: Data(contentsOf: url))
    }

    /// Replays `entries`; returns one message per problem (unknown id, outcome different from the documented one).
    static func replay(_ entries: [PropertyRegressionEntry], registry: [String: PropertyReplay]) -> [String] {
        var problems: [String] = []
        for entry in entries {
            if modelsOwned.contains(entry.property) { continue }
            guard let run = registry[entry.property] else {
                problems.append("unknown property id '\(entry.property)' in property-regressions.json")
                continue
            }
            let expectFailure = entry.expect == "fail"
            do {
                let failure = try run(PropertyEnvironment(seed: entry.seed))
                if failure != nil && !expectFailure { problems.append("\(entry.property) seed \(entry.seed) (\(entry.status)) failed: \(failure!)") }
                if failure == nil && expectFailure { problems.append("\(entry.property) seed \(entry.seed) is documented as failing but passes") }
            } catch {
                problems.append("\(entry.property) seed \(entry.seed) threw \(error)")
            }
        }
        return problems
    }
}

final class PropertyRegressionTests: XCTestCase {
    func testCommittedRegressionFileReplaysWithItsDocumentedOutcome() throws {
        let entries = try PropertyRegistry.loadCommittedEntries()
        for entry in entries {
            XCTAssertTrue(["fixed", "known"].contains(entry.status), "status of \(entry.property)")
            XCTAssertFalse(entry.reason.isEmpty, "reason of \(entry.property)")
        }
        XCTAssertEqual(PropertyRegistry.replay(entries, registry: PropertyRegistry.navigation), [])
    }

    func testEmptyFilePasses() {
        XCTAssertEqual(PropertyRegistry.replay([], registry: PropertyRegistry.navigation), [])
    }

    func testUnknownPropertyIdFailsAndNamesTheId() throws {
        let entry = try JSONDecoder().decode(
            [PropertyRegressionEntry].self,
            from: Data(#"[{"property":"ZZ9","seed":1,"status":"known","reason":"x"}]"#.utf8)
        )
        let problems = PropertyRegistry.replay(entry, registry: PropertyRegistry.navigation)
        XCTAssertEqual(problems.count, 1)
        XCTAssertTrue(problems[0].contains("ZZ9"))
    }

    func testEntryReplaysExactlyOneCaseWithItsSeed() throws {
        var seen: [UInt64] = []
        let registry: [String: PropertyReplay] = [
            "T1": { environment in
                forAll("T1", environment: environment) { rng, _ in
                    seen.append(rng.next())
                    return nil
                }
            }
        ]
        let entry = try JSONDecoder().decode(
            [PropertyRegressionEntry].self, from: Data(#"[{"property":"T1","seed":12345,"status":"fixed","reason":"x"}]"#.utf8)
        )
        XCTAssertEqual(PropertyRegistry.replay(entry, registry: registry), [])
        var expected = SplitMix64(seed: 12345)
        XCTAssertEqual(seen, [expected.next()])
    }

    func testDocumentedFailureIsAssertedBothWays() throws {
        let registry: [String: PropertyReplay] = [
            "T2": { environment in forAll("T2", environment: environment) { _, _ in "always" } },
            "T3": { environment in forAll("T3", environment: environment) { _, _ in nil } },
        ]
        let entries = try JSONDecoder().decode(
            [PropertyRegressionEntry].self,
            from: Data(#"[{"property":"T2","seed":1,"status":"known","expect":"fail","reason":"x"},{"property":"T3","seed":1,"status":"known","expect":"fail","reason":"x"}]"#.utf8)
        )
        let problems = PropertyRegistry.replay(entries, registry: registry)
        XCTAssertEqual(problems.count, 1)
        XCTAssertTrue(problems[0].contains("T3"))
    }

    /// Every id of the design table has a registered replay closure (P1, G1 and P5 live in the Models tests).
    func testRegistryCoversTheDesignTable() {
        let required = ["P2", "P3", "P4", "G2", "G3", "G4", "G5", "G6", "G7", "F1", "F2"]
        for id in required { XCTAssertNotNil(PropertyRegistry.navigation[id], id) }
        XCTAssertEqual(PropertyRegistry.modelsOwned, ["P1", "G1", "P5"])
    }
}
