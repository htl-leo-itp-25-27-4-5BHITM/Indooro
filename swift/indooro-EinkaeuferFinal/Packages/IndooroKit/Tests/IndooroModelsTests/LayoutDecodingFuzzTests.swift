import IndooroModels
import IndooroPropertyKit
import IndooroTestSupport
import XCTest

/// P5: decoding `LayoutData` from JSON with one mutated element value returns or throws, and a returned element has a
/// canonical or `nil` beacon UUID.
enum LayoutDecodingProperties {
    struct Fixture {
        let name: String
        let root: [String: Any]
    }

    static func fixtures() throws -> [Fixture] {
        func object(_ data: Data) throws -> [String: Any] {
            try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        }
        let demo = try object(TestFixtures.data("Layouts/layout-demosupermarkt.json"))
        let current = try object(TestFixtures.data("store-layout-current.json"))
        let rotated = try object(TestFixtures.data("store-layout-rotated-shelf-no-label.json"))
        return [
            Fixture(name: "demosupermarkt", root: withBeacon(demo)),
            Fixture(name: "store-layout-current", root: withBeacon(try XCTUnwrap(current["layout"] as? [String: Any]))),
            Fixture(name: "rotated-shelf", root: withBeacon(try XCTUnwrap(rotated["layout"] as? [String: Any]))),
        ]
    }

    /// The fixtures contain no beacon element, so one is appended that carries every identity key the decoder reads.
    private static func withBeacon(_ root: [String: Any]) -> [String: Any] {
        var result = root
        var elements = (root["elements"] as? [[String: Any]]) ?? []
        elements.append([
            "id": 990_001, "type": "beacon", "x": 3.5, "y": 4.5,
            "beaconId": "B-1", "beaconUUID": "11111111-2222-3333-4444-555555555555",
            "beaconMajor": 1, "beaconMinor": 2, "measuredPowerDbm": -59,
            "uuid": "AAAAAAAA-2222-3333-4444-555555555555", "major": 3, "minor": 4,
            "beaconCode": "C-1", "identityKey": "11111111-2222-3333-4444-555555555555:1:2",
        ])
        result["elements"] = elements
        return result
    }

    static let identityKeys = [
        "beaconUUID", "uuid", "beaconMajor", "beaconMinor", "major", "minor", "identityKey",
        "measuredPowerDbm", "beaconId", "beaconCode", "meter", "category", "rotation", "id", "x", "y", "width", "height",
    ]

    /// Mutated values over the whole numeric range. Numbers outside `Int` or `Int64` used to abort the process
    /// (`"beaconMajor": 1e30`); since fix-layout-decoding-number-overflow (EP-104) they throw `DecodingError`, so this
    /// property covers them too.
    /// Numbers outside the `Int` / `Int64` range, `UInt64.max` arrives as `Double`.
    static let extremeNumbers: [any Sendable] = [
        1e30, -1e30, Double(Int.max), 9.3e18, -9.3e18, UInt64.max, Double.greatestFiniteMagnitude,
        -Double.greatestFiniteMagnitude,
    ]

    static func mutatedValue(_ rng: inout SplitMix64, key: String) -> Any? {
        switch rng.nextInt(in: 0...10) {
        case 0: return String(rng.nextInt(in: -100_000...100_000))      // number as string
        case 1: return Double(rng.nextInt(in: -1000...1000)) + 0.5       // number with fraction
        case 2: return NSNull()
        case 3: return nil                                             // missing key
        case 4: return rng.nextInt(in: -9...9)
        case 5: return randomUnicodeString(&rng, maxLength: 20)
        case 6: return rng.nextBool()
        case 7: return Int64.max - Int64(rng.nextInt(in: 0...3))        // huge but representable
        case 8:
            if rng.nextBool() { return rng.element(of: extremeNumbers) }
            let parts = rng.nextInt(in: 0...5)
            let segments = (0..<parts).map { _ in
                rng.nextBool() ? String(rng.nextInt(in: 0...70_000)) : randomUnicodeString(&rng, maxLength: 12)
            }
            return segments.joined(separator: ":")
        default:
            let uuid = randomUUID(&rng)
            return rng.element(of: uuidSpellings(of: uuid, &rng))
        }
    }

    static func p5(fixtures: [Fixture], environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("P5", iterations: 100, environment: environment) { rng, _ in
            let fixture = rng.element(of: fixtures)
            var root = fixture.root
            var elements = root["elements"] as! [[String: Any]]
            // Beacon element (last) half of the time, otherwise any element.
            let target = rng.nextBool() ? elements.count - 1 : rng.nextInt(in: 0...(elements.count - 1))
            for _ in 0..<rng.nextInt(in: 1...3) {
                let key = rng.element(of: identityKeys)
                if let value = mutatedValue(&rng, key: key) {
                    elements[target][key] = value
                } else {
                    elements[target].removeValue(forKey: key)
                }
            }
            root["elements"] = elements
            // Root level: `layoutId` and the grid size take the same values.
            if rng.nextInt(in: 0...3) == 0, let value = mutatedValue(&rng, key: "layoutId") { root["layoutId"] = value }
            if rng.nextInt(in: 0...3) == 0, let value = mutatedValue(&rng, key: "gridSize") {
                root["gridSize"] = ["width": value, "height": 10]
            }
            guard let data = try? JSONSerialization.data(withJSONObject: root) else { return nil }
            let layout: LayoutData
            do { layout = try JSONDecoder().decode(LayoutData.self, from: data) } catch { return nil }
            for element in layout.elements {
                if let uuid = element.beaconUUID, !UUIDNormalizerProperties.isCanonical(uuid) {
                    return "element \(element.id) has non-canonical beaconUUID \(uuid.debugDescription) (fixture \(fixture.name))"
                }
            }
            return nil
        }
    }
}

final class LayoutDecodingFuzzTests: XCTestCase {
    func testP5MutatedFixtureValuesNeverTrapAndKeepCanonicalUUIDs() throws {
        assertProperty(LayoutDecodingProperties.p5(fixtures: try LayoutDecodingProperties.fixtures()))
    }

    func testIdentityKeyWithRandomPartsDecodesToNilOrCanonical() throws {
        let fixtures = try LayoutDecodingProperties.fixtures()
        try assertProperty(forAll("P5.identityKey", iterations: 100) { rng, _ in
            var root = fixtures[0].root
            var elements = root["elements"] as! [[String: Any]]
            let parts = rng.nextInt(in: 0...5)
            let key = (0..<parts).map { position -> String in
                position == 0 && rng.nextBool()
                    ? rng.element(of: uuidSpellings(of: randomUUID(&rng), &rng))
                    : (rng.nextBool() ? String(rng.nextInt(in: -5...70_000)) : randomUnicodeString(&rng, maxLength: 10))
            }.joined(separator: ":")
            var beacon = elements[elements.count - 1]
            for stale in ["beaconUUID", "uuid", "beaconMajor", "beaconMinor", "major", "minor"] { beacon.removeValue(forKey: stale) }
            beacon["identityKey"] = key
            elements[elements.count - 1] = beacon
            root["elements"] = elements
            let data = try JSONSerialization.data(withJSONObject: root)
            guard let layout = try? JSONDecoder().decode(LayoutData.self, from: data) else { return nil }
            let element = layout.elements[layout.elements.count - 1]
            if let uuid = element.beaconUUID, !UUIDNormalizerProperties.isCanonical(uuid) { return "uuid \(uuid) for key \(key.debugDescription)" }
            let segments = key.split(separator: ":", omittingEmptySubsequences: false)
            if segments.count < 3, element.beaconUUID != nil || element.beaconMajor != nil || element.beaconMinor != nil {
                return "identityKey with \(segments.count) parts produced an identity: \(key.debugDescription)"
            }
            return nil
        })
    }

    /// Every reproduced out-of-range input decodes in process (no trap) and either throws a `DecodingError` or
    /// yields a bounded element. These inputs killed the process before EP-104, so they cannot sit in the
    /// seed-based `property-regressions.json`.
    func testOutOfRangeNumbersAtEveryNumericKeyNeverTrap() throws {
        let fixture = try XCTUnwrap(try LayoutDecodingProperties.fixtures().first)
        var thrown = 0
        for value in LayoutDecodingProperties.extremeNumbers {
            for key in ["beaconMajor", "beaconMinor", "measuredPowerDbm", "major", "minor", "x", "y", "width", "height"] {
                var root = fixture.root
                var elements = root["elements"] as! [[String: Any]]
                elements[elements.count - 1][key] = value
                root["elements"] = elements
                do {
                    _ = try JSONDecoder().decode(LayoutData.self, from: JSONSerialization.data(withJSONObject: root))
                } catch is DecodingError { thrown += 1 }
            }
            for patch: (inout [String: Any]) -> Void in [
                { $0["layoutId"] = value },
                { $0["gridSize"] = ["width": value, "height": 10] },
                { $0["gridSize"] = ["width": 10, "height": value] },
            ] {
                var root = fixture.root
                patch(&root)
                do {
                    _ = try JSONDecoder().decode(LayoutData.self, from: JSONSerialization.data(withJSONObject: root))
                } catch is DecodingError { thrown += 1 }
            }
        }
        XCTAssertGreaterThan(thrown, 0)
    }
}
