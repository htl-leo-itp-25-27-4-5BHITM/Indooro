import IndooroModels
import IndooroPropertyKit
import XCTest

/// P1: spellings, idempotence and arbitrary text for `BeaconUUIDNormalizer`.
enum UUIDNormalizerProperties {
    /// True for `8-4-4-4-12` lowercase hex, 36 characters.
    static func isCanonical(_ text: String) -> Bool {
        let scalars = Array(text.unicodeScalars)
        guard scalars.count == 36 else { return false }
        for (index, scalar) in scalars.enumerated() {
            if [8, 13, 18, 23].contains(index) {
                if scalar != "-" { return false }
            } else if !(("0"..."9").contains(scalar) || ("a"..."f").contains(scalar)) {
                return false
            }
        }
        return true
    }

    static func p1(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("P1", iterations: 200, environment: environment) { rng, index in
            let uuid = randomUUID(&rng)
            let expected = uuid.uuidString.lowercased()
            for spelling in uuidSpellings(of: uuid, &rng) {
                guard let normalized = BeaconUUIDNormalizer.normalizedUUIDString(from: spelling) else {
                    return "spelling \(spelling.debugDescription) was rejected"
                }
                if normalized != expected { return "spelling \(spelling.debugDescription) gave \(normalized), expected \(expected)" }
                if BeaconUUIDNormalizer.normalizedUUIDString(from: normalized) != normalized {
                    return "not idempotent for \(normalized)"
                }
                if BeaconUUIDNormalizer.uuid(from: spelling) != uuid { return "uuid(from:) differs for \(spelling.debugDescription)" }
            }

            // Arbitrary text: nil or canonical, and a fixed point of the function.
            let text = randomUnicodeString(&rng, maxLength: growingSize(caseIndex: index, minimum: 0, maximum: 60))
            for candidate in [text, expected + text, text + expected, String(expected.dropLast()) + text] {
                if let result = BeaconUUIDNormalizer.normalizedUUIDString(from: candidate) {
                    if !isCanonical(result) { return "result \(result.debugDescription) of \(candidate.debugDescription) is not canonical" }
                    if BeaconUUIDNormalizer.normalizedUUIDString(from: result) != result { return "not idempotent for \(result)" }
                }
            }

            // 32 hex digits with one non-hex scalar, wrong lengths, full-width digits.
            let bare = Array(uuid.uuidString.replacingOccurrences(of: "-", with: ""))
            var broken = bare
            broken[rng.nextInt(in: 0...31)] = rng.element(of: ["g", "G", "z", " ", "\u{FF10}", "\u{FF21}", "\u{0661}", "\u{301}", "{"])
            if BeaconUUIDNormalizer.normalizedUUIDString(from: String(broken)) != nil {
                return "32 characters with a non-hex scalar were accepted: \(String(broken).debugDescription)"
            }
            if BeaconUUIDNormalizer.normalizedUUIDString(from: String(bare.dropLast())) != nil { return "31 hex digits accepted" }
            if BeaconUUIDNormalizer.normalizedUUIDString(from: String(bare) + "a") != nil { return "33 hex digits accepted" }
            let fullWidth = String(bare.map { character -> Character in
                if let digit = character.wholeNumberValue, character.isASCII, digit < 10,
                   let scalar = Unicode.Scalar(0xFF10 + UInt32(digit)) { return Character(scalar) }
                return character
            })
            if fullWidth != String(bare), BeaconUUIDNormalizer.normalizedUUIDString(from: fullWidth) != nil {
                return "full-width digits accepted: \(fullWidth)"
            }
            return nil
        }
    }
}

final class UUIDNormalizerPropertyTests: XCTestCase {
    func testP1SpellingsIdempotenceAndArbitraryText() {
        assertProperty(UUIDNormalizerProperties.p1())
    }

    func testEmptyAndNilInputs() {
        XCTAssertNil(BeaconUUIDNormalizer.uuid(from: nil))
        XCTAssertNil(BeaconUUIDNormalizer.normalizedUUIDString(from: ""))
        XCTAssertNil(BeaconUUIDNormalizer.normalizedUUIDString(from: " \n{}\t"))
    }
}
