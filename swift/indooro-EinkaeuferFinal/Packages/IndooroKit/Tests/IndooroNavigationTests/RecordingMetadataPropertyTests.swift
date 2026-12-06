import IndooroNavigation
import IndooroNavigationTestKit
import XCTest

/// P4: `RecordingMetadata` validators against an ASCII oracle, label ranges and the documented charsets.
enum RecordingMetadataProperties {
    /// ASCII digit by scalar value (not by `Character` comparison, which orders by Unicode collation).
    static func isASCIIDigit(_ scalar: Unicode.Scalar) -> Bool { scalar.value >= 0x30 && scalar.value <= 0x39 }

    /// `^<prefix>[0-9]{1,maxDigits}$` over unicode scalars.
    static func oracle(_ text: String, prefix: String, maxDigits: Int) -> Bool {
        let scalars = Array(text.unicodeScalars)
        let head = Array(prefix.unicodeScalars)
        guard scalars.count > head.count, Array(scalars.prefix(head.count)) == head else { return false }
        let digits = scalars.dropFirst(head.count)
        return digits.count <= maxDigits && digits.allSatisfy(isASCIIDigit)
    }

    static let alphabet: [Character] = [
        "M", "s", "y", "n", "c", "-", "0", "1", "5", "9", "7", "\u{0661}", "\u{0662}", "\u{FF11}", "\u{FF19}", " ", "\n", "\t",
    ]

    static func p4(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("P4", iterations: 200, environment: environment) { rng, _ in
            let random = randomString(&rng, alphabet: alphabet, maxLength: 12)
            // Plausible near-misses: the real shape with one character replaced or appended.
            let marker = "M" + String(rng.nextInt(in: 0...1200))
            let sync = "sync-" + String(rng.nextInt(in: 0...12_000))
            var candidates = [random, marker, sync, marker + String(rng.element(of: alphabet)), sync + String(rng.element(of: alphabet))]
            candidates.append("M" + randomString(&rng, alphabet: alphabet, maxLength: 5))
            candidates.append("sync-" + randomString(&rng, alphabet: alphabet, maxLength: 6))
            for text in candidates {
                let marker = RecordingMetadata.isValidMarker(text)
                if marker != oracle(text, prefix: "M", maxDigits: 3) {
                    return "isValidMarker(\(text.debugDescription)) = \(marker), oracle says \(!marker)"
                }
                let sync = RecordingMetadata.isValidSyncLabel(text)
                if sync != oracle(text, prefix: "sync-", maxDigits: 4) {
                    return "isValidSyncLabel(\(text.debugDescription)) = \(sync), oracle says \(!sync)"
                }
            }
            let number = rng.nextInt(in: -50...10_050)
            if let label = RecordingMetadata.markerLabel(number) {
                if !(0...999).contains(number) || !RecordingMetadata.isValidMarker(label) { return "markerLabel(\(number)) = \(label)" }
            } else if (0...999).contains(number) { return "markerLabel(\(number)) is nil" }
            if let label = RecordingMetadata.syncLabel(number) {
                if !(0...9999).contains(number) || !RecordingMetadata.isValidSyncLabel(label) { return "syncLabel(\(number)) = \(label)" }
            } else if (0...9999).contains(number) { return "syncLabel(\(number)) is nil" }
            return nil
        }
    }

    /// Scalars that attach to the previous character in one grapheme cluster (combining marks, joiner, variation
    /// selector, keycap).
    static let extenders: [Unicode.Scalar] = ["\u{0300}", "\u{0301}", "\u{036F}", "\u{200D}", "\u{FE0F}", "\u{20E3}"]

    /// KNOWN DEFECT (EP-69, found, not fixed): `isDigits` compares `Character`s with `>= "0" && <= "9"`, which orders by
    /// Unicode collation, so an ASCII digit followed by a combining or extending scalar is still "a digit":
    /// `isValidMarker("M5\u{301}")` is `true` (not for a last digit 9) although the documented format is `^M[0-9]{1,3}$`. This characterises
    /// today's behaviour (documents current behaviour, not a requirement); the property fails, and must be updated
    /// together with the fix, once production code rejects such input.
    static func p4Combining(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("P4.combining", iterations: 100, environment: environment) { rng, _ in
            let digits = String((0..<rng.nextInt(in: 1...3)).map { _ in Character(Unicode.Scalar(UInt8(48 + rng.nextInt(in: 0...9)))) })
            let tail = String(rng.element(of: extenders))
            let marker = "M" + digits + tail
            let syncDigits = String(digits.prefix(rng.nextInt(in: 1...digits.count)))
            let sync = "sync-" + syncDigits + tail
            if oracle(marker, prefix: "M", maxDigits: 3) || oracle(sync, prefix: "sync-", maxDigits: 4) {
                return "the oracle accepts a string with an extender scalar"
            }
            // "9" + extender sorts after "9", so only a last digit below 9 is accepted today.
            let markerExpected = digits.last != "9"
            let syncExpected = syncDigits.last != "9"
            if RecordingMetadata.isValidMarker(marker) != markerExpected || RecordingMetadata.isValidSyncLabel(sync) != syncExpected {
                return "behaviour changed for \(marker.debugDescription) / \(sync.debugDescription); update the characterisation"
            }
            return nil
        }
    }

    static let appAllowed = Set("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz .()_-")
    static let deviceAllowed = Set("0123456789,_ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
    static let devicePrefixes = ["iPhone", "iPad", "iPod", "arm64", "x86_64"]

    static func p4Strings(environment: PropertyEnvironment = .current) -> PropertyFailure? {
        forAll("P4.strings", iterations: 200, environment: environment) { rng, index in
            let limit = growingSize(caseIndex: index, minimum: 0, maximum: 80)
            let short = rng.nextBool() ? nil : randomUnicodeString(&rng, maxLength: limit)
            let build = rng.nextBool() ? nil : randomUnicodeString(&rng, maxLength: limit)
            let app = RecordingMetadata.appString(shortVersion: short, build: build)
            if app.count > 32 { return "appString has \(app.count) characters" }
            if let bad = app.first(where: { !appAllowed.contains($0) }) { return "appString contains \(bad.debugDescription)" }

            let machine = rng.nextBool() ? randomUnicodeString(&rng, maxLength: limit)
                : rng.element(of: ["iPhone", "iPad", "iPod", "x86_64", "arm64", "Mac"]) + randomUnicodeString(&rng, maxLength: limit)
            let model = RecordingMetadata.deviceModelString(machine: machine)
            if model.count > 32 { return "deviceModelString has \(model.count) characters" }
            if let bad = model.first(where: { !deviceAllowed.contains($0) }) { return "deviceModelString contains \(bad.debugDescription)" }
            if model != "arm64", !devicePrefixes.contains(where: { model.hasPrefix($0) }) { return "deviceModelString \(model) has no known prefix" }

            let major = rng.nextInt(in: 0...40), minor = rng.nextInt(in: 0...20), patch = rng.nextInt(in: 0...5)
            let os = RecordingMetadata.osString(major: major, minor: minor, patch: patch)
            let expected = patch > 0 ? "iOS \(major).\(minor).\(patch)" : "iOS \(major).\(minor)"
            if os != expected { return "osString = \(os), expected \(expected)" }
            return nil
        }
    }
}

final class RecordingMetadataPropertyTests: XCTestCase {
    func testP4ValidatorsAgreeWithAsciiOracle() {
        assertProperty(RecordingMetadataProperties.p4())
    }

    func testNonASCIIDigitsAreNotMarkers() {
        XCTAssertFalse(RecordingMetadata.isValidMarker("M\u{0661}\u{0662}"))
        XCTAssertTrue(RecordingMetadata.isValidMarker("M12"))
        XCTAssertFalse(RecordingMetadata.isValidMarker("M\u{FF11}"))
        XCTAssertFalse(RecordingMetadata.isValidSyncLabel("sync-\u{0661}"))
        XCTAssertTrue(RecordingMetadata.isValidSyncLabel("sync-0012"))
    }

    func testKnownDefectDigitWithCombiningScalarIsAcceptedAsMarker() {
        XCTAssertTrue(RecordingMetadata.isValidMarker("M5\u{301}"), "documents current behaviour, not a requirement")
        XCTAssertTrue(RecordingMetadata.isValidMarker("M1\u{20E3}"), "documents current behaviour, not a requirement")
        XCTAssertFalse(RecordingMetadataProperties.oracle("M5\u{301}", prefix: "M", maxDigits: 3))
        assertProperty(RecordingMetadataProperties.p4Combining())
    }

    func testP4AppDeviceAndOsStrings() {
        assertProperty(RecordingMetadataProperties.p4Strings())
    }
}
