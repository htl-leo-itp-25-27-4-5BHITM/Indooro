import Foundation
import IndooroNavigation
import IndooroNavigationTestKit
import XCTest

/// P2 and P3: `NavigationRecordLine.jsonl` and `parse(jsonl:)` round trip and fuzz.
enum RecordingParserProperties {
    /// Characters `parse(jsonl:)` treats as line breaks: they must not appear raw inside generated strings.
    static func safeText(_ rng: inout SplitMix64, maxLength: Int) -> String {
        String(randomUnicodeString(&rng, maxLength: maxLength).filter { !$0.isNewline })
    }

    /// Time stamps are arbitrary finite doubles; `x` and `y` are multiples of 0.25 so the `Float` round trip is exact.
    static func quarter(_ rng: inout SplitMix64) -> Float { Float(rng.nextInt(in: -4000...4000)) / 4 }

    static func optional<T>(_ rng: inout SplitMix64, _ make: (inout SplitMix64) -> T) -> T? {
        rng.nextBool() ? make(&rng) : nil
    }

    static func stop(_ rng: inout SplitMix64) -> RecordedStop {
        RecordedStop(id: safeText(&rng, maxLength: 8), title: safeText(&rng, maxLength: 20), x: quarter(&rng), y: quarter(&rng))
    }

    /// One line of the given kind index `0...8` (all cases of `NavigationRecordLine`).
    static func line(kind: Int, _ rng: inout SplitMix64) -> NavigationRecordLine {
        let t = randomFiniteDouble(&rng, maxExponent: 6)
        switch kind {
        case 0:
            return .measurement(MeasurementRecord(
                t: t, source: rng.element(of: [.rssi, .ranging]), beacon: safeText(&rng, maxLength: 12),
                rssi: rng.nextInt(in: -120...0),
                accuracy: optional(&rng) { $0.nextDouble(in: 0...30) },
                proximity: optional(&rng) { $0.element(of: [.immediate, .near, .far, .unknown]) },
                txPower: optional(&rng) { Float($0.nextInt(in: -100...0)) }
            ))
        case 1:
            return .layout(LayoutRecord(
                t: t, layoutId: optional(&rng) { safeText(&$0, maxLength: 10) }, revision: rng.nextInt(in: 0...1000),
                shopName: optional(&rng) { safeText(&$0, maxLength: 20) }
            ))
        case 2:
            let kinds: [NavigationEventKind] = [
                .startTour, .stopDone, .stopSkipped, .listChanged, .replan, .routeModeToggled,
                .calibrate, .stopTour, .setTarget, .clearTarget,
            ]
            let plan = optional(&rng) { rng in (0..<rng.nextInt(in: 0...4)).map { _ in stop(&rng) } }
            return .event(EventRecord(
                t: t, kind: rng.element(of: kinds), plan: plan,
                x: optional(&rng) { quarter(&$0) }, y: optional(&rng) { quarter(&$0) }, optimize: optional(&rng) { $0.nextBool() }
            ))
        case 3:
            return .truth(TruthRecord(
                t: t, x: quarter(&rng), y: quarter(&rng),
                marker: optional(&rng) { "M\($0.nextInt(in: 0...999))" }, kind: optional(&rng) { $0.element(of: [.marker, .continuous]) }
            ))
        case 4:
            return .step(StepRecord(
                t: t, steps: rng.nextInt(in: 0...100_000), distance: optional(&rng) { $0.nextDouble(in: 0...5000) }, source: "pedometer"
            ))
        case 5:
            return .heading(HeadingRecord(t: t, degrees: rng.nextDouble(in: 0...360), accuracy: rng.nextDouble(in: 0...90), source: "compass"))
        case 6:
            return .scan(ScanRecord(t: t, major: rng.nextInt(in: 0...65535), minor: rng.nextInt(in: 0...65535), rssi: rng.nextInt(in: -120...0)))
        case 7:
            return .sync(SyncRecord(t: t, label: "sync-\(rng.nextInt(in: 0...9999))"))
        default:
            let source: RecordingSource? = optional(&rng) { rng in
                rng.nextBool()
                    ? .simulator(generator: "g", version: "1", seed: rng.nextInt(in: 0...1_000_000), scenarioId: "s", parameterHash: "h")
                    : .dataset(DatasetSource(
                        datasetId: safeText(&rng, maxLength: 8), licence: "l", citation: safeText(&rng, maxLength: 30), converter: "c",
                        doi: optional(&rng) { safeText(&$0, maxLength: 8) }, url: nil, archiveSha256: nil
                    ))
            }
            return .session(SessionRecord(
                t: t, schema: rng.element(of: ["indooro-recording/2", "indooro-recording/3"]),
                app: optional(&rng) { safeText(&$0, maxLength: 10) }, deviceModel: optional(&rng) { _ in "iPhone14,2" },
                os: optional(&rng) { _ in "iOS 18.5" },
                origin: optional(&rng) { $0.element(of: [.measured, .external, .simulated]) },
                receiver: optional(&rng) { safeText(&$0, maxLength: 6) },
                scenario: optional(&rng) { $0.element(of: SessionScenario.allCases) },
                role: optional(&rng) { $0.element(of: SessionRole.allCases) },
                shadowMode: optional(&rng) { $0.nextBool() },
                environment: optional(&rng) { rng in
                    RecordingEnvironment(layoutId: optional(&rng) { safeText(&$0, maxLength: 6) }, beaconCount: rng.nextInt(in: 0...50), ceilingHeightM: nil)
                },
                source: source,
                beacons: optional(&rng) { rng in
                    (0..<rng.nextInt(in: 0...3)).map { _ in
                        DeclaredBeacon(id: safeText(&rng, maxLength: 6), x: Double(quarter(&rng)), y: Double(quarter(&rng)), measuredPower: -59, txPower: nil, intervalMs: nil)
                    }
                }
            ))
        }
    }

    static func lines(_ rng: inout SplitMix64, maxCount: Int) -> [NavigationRecordLine] {
        (0..<rng.nextInt(in: 0...maxCount)).map { _ in line(kind: rng.nextInt(in: 0...8), &rng) }
    }

    static let unknownLines = [
        #"{"type":"future","v":1}"#, #"{"type":"","x":[1,2,{"a":null}]}"#, #"{"type":"Measurement","t":1}"#,
        #"{"type":"hologram","t":-3.5,"nested":{"deep":[[[]]]}}"#,
    ]

    /// `lines` as JSONL text with unknown-type lines, blank lines and CRLF line ends at random places.
    static func decorated(_ lines: [NavigationRecordLine], _ rng: inout SplitMix64) throws -> String {
        var pieces: [String] = []
        for line in lines {
            while rng.nextInt(in: 0...3) == 0 {
                pieces.append(rng.nextBool() ? rng.element(of: unknownLines) : rng.element(of: ["", "   ", "\t"]))
            }
            pieces.append(try line.jsonLine())
        }
        while rng.nextInt(in: 0...3) == 0 { pieces.append(rng.element(of: unknownLines)) }
        return pieces.map { $0 + (rng.nextBool() ? "\r\n" : "\n") }.joined()
    }

    static func p2(environment: PropertyEnvironment = .current) throws -> PropertyFailure? {
        try forAll("P2", iterations: 100, environment: environment) { rng, index in
            let generated = lines(&rng, maxCount: growingSize(caseIndex: index, minimum: 0, maximum: 30))
            let plain = try NavigationRecordLine.jsonl(generated)
            let parsedPlain = try NavigationRecordLine.parse(jsonl: plain)
            if parsedPlain != generated { return "parse(jsonl(lines)) differs for \(generated.count) lines" }
            let parsedDecorated = try NavigationRecordLine.parse(jsonl: try decorated(generated, &rng))
            if parsedDecorated != generated { return "unknown, blank or CRLF lines changed the result for \(generated.count) lines" }
            return nil
        }
    }

    /// Mutation of valid output. The result is text again (a cut UTF-8 sequence becomes U+FFFD).
    static func mutate(_ valid: String, _ rng: inout SplitMix64) -> String {
        var text = valid
        for _ in 0..<rng.nextInt(in: 1...3) {
            switch rng.nextInt(in: 0...6) {
            case 0: text = String(decoding: JSONMutator.flipByte(Array(text.utf8), &rng), as: UTF8.self)
            case 1: text = String(decoding: JSONMutator.truncate(Array(text.utf8), &rng), as: UTF8.self)
            case 2: text = JSONMutator.duplicateLine(text, &rng)
            case 3: text = JSONMutator.swapLines(text, &rng)
            case 4: text = JSONMutator.swapTypeToken(text, &rng)
            case 5: text = JSONMutator.injectControl(text, &rng)
            default:
                text += "\n{\"type\":\"sync\",\"t\":1,\"label\":\"x\",\"pad\":" + JSONMutator.nestingBomb(depth: rng.nextInt(in: 50...700)) + "}\n"
            }
        }
        return text
    }

    /// Seconds one `parse` may take (a parser loop would otherwise hang CI).
    static let timeLimit: TimeInterval = 2

    /// Runs `parse` and reports a trap-free outcome: `nil` when it returned or threw within the limit.
    static func parseWithinLimit(_ text: String) -> String? {
        let start = Date()
        _ = try? NavigationRecordLine.parse(jsonl: text)
        let elapsed = Date().timeIntervalSince(start)
        return elapsed > timeLimit ? "parse took \(elapsed) s for \(text.utf8.count) bytes" : nil
    }

    static func p3(environment: PropertyEnvironment = .current) throws -> PropertyFailure? {
        try forAll("P3", iterations: 100, environment: environment) { rng, index in
            let generated = lines(&rng, maxCount: growingSize(caseIndex: index, minimum: 1, maximum: 12))
            let valid = try NavigationRecordLine.jsonl(generated)
            return parseWithinLimit(mutate(valid, &rng))
        }
    }
}

final class RecordingParserPropertyTests: XCTestCase {
    func testP2RoundTripAndUnknownBlankCRLFLines() throws {
        assertProperty(try RecordingParserProperties.p2())
    }

    func testP2AllLineKindsAreGenerated() {
        var rng = SplitMix64(seed: 5)
        let kinds = Set((0..<200).map { _ in RecordingParserProperties.line(kind: rng.nextInt(in: 0...8), &rng) }.map { line -> Int in
            switch line {
            case .measurement: return 0
            case .layout: return 1
            case .event: return 2
            case .truth: return 3
            case .step: return 4
            case .heading: return 5
            case .scan: return 6
            case .sync: return 7
            case .session: return 8
            }
        })
        XCTAssertEqual(kinds, Set(0...8))
    }

    func testNonFiniteTimestampThrowsOrRoundTrips() {
        for value in [Double.nan, .infinity, -.infinity] {
            let line = NavigationRecordLine.sync(SyncRecord(t: value, label: "sync-1"))
            if let text = try? NavigationRecordLine.jsonl([line]) {
                XCTAssertNotNil(try? NavigationRecordLine.parse(jsonl: text), "\(value) was written but cannot be read")
            }
        }
    }

    func testP3MutatedRecordingsNeverTrapAndFinishInTime() throws {
        assertProperty(try RecordingParserProperties.p3())
    }

    func testNestingBombThrowsOrReturns() {
        let bomb = #"{"type":"sync","t":1,"label":"x","pad":"# + JSONMutator.nestingBomb(depth: 600) + "}"
        XCTAssertNil(RecordingParserProperties.parseWithinLimit(bomb))
        XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: bomb), "a 600 level nesting is expected to be refused")
        let bareBomb = JSONMutator.nestingBomb(depth: 600)
        XCTAssertThrowsError(try NavigationRecordLine.parse(jsonl: bareBomb))
        // Far deeper input must be refused without exhausting the stack.
        let deep = #"{"type":"sync","t":1,"label":"x","pad":"# + JSONMutator.nestingBomb(depth: 100_000) + "}"
        XCTAssertNil(RecordingParserProperties.parseWithinLimit(deep))
    }

    func testOneMegabyteLineThreeTimes() {
        for run in 0..<3 {
            var rng = SplitMix64(seed: UInt64(run))
            let pad = JSONMutator.repeatLine("abcdefgh", toBytes: 1_000_000)
            let unknown = #"{"type":"future","pad":"\#(pad)"}"#
            let known = #"{"type":"sync","t":1,"label":"\#(pad)"}"#
            let broken = String(decoding: JSONMutator.flipByte(Array(known.utf8), &rng), as: UTF8.self)
            XCTAssertNil(RecordingParserProperties.parseWithinLimit(unknown))
            XCTAssertEqual((try? NavigationRecordLine.parse(jsonl: unknown))?.count, 0)
            XCTAssertNil(RecordingParserProperties.parseWithinLimit(known))
            XCTAssertNil(RecordingParserProperties.parseWithinLimit(broken))
        }
    }

    /// `parse(jsonl:)` splits on every `Character.isNewline`, including U+0085, U+2028 and U+2029, which
    /// `JSONEncoder` writes unescaped. This characterises what happens to a title that contains one.
    func testLineSeparatorScalarsInsideStringsAreCharacterised() throws {
        for scalar in ["\u{85}", "\u{2028}", "\u{2029}", "\u{0B}", "\u{0C}"] {
            let line = NavigationRecordLine.layout(LayoutRecord(t: 1, layoutId: "a\(scalar)b", revision: 1, shopName: nil))
            let text = try NavigationRecordLine.jsonl([line])
            let parsed = try? NavigationRecordLine.parse(jsonl: text)
            // Either the scalar survives the round trip or the parse is refused; it must not be silently altered.
            XCTAssertTrue(parsed == [line] || parsed == nil, "scalar \(scalar.unicodeScalars.first!.value) altered the recording")
        }
    }
}
