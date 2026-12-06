import XCTest
@testable import IndooroPropertyKit

final class PropertyRunnerTests: XCTestCase {
    private let plain = PropertyEnvironment()

    func testSameSeedGivesSameCases() {
        func record() -> [UInt64] {
            var draws: [UInt64] = []
            _ = forAll("runner.same", iterations: 25, environment: plain) { rng, _ in
                draws.append(rng.next())
                return nil
            }
            return draws
        }
        let first = record()
        XCTAssertEqual(first.count, 25)
        XCTAssertEqual(first, record())
        XCTAssertEqual(Set(first).count, first.count, "per-case seeds must differ")
    }

    func testDifferentNamesGiveDifferentSeeds() {
        XCTAssertNotEqual(
            caseSeed(baseSeed: 1, name: "a", caseIndex: 0),
            caseSeed(baseSeed: 1, name: "b", caseIndex: 0)
        )
        XCTAssertEqual(fnv1a(""), 0xCBF2_9CE4_8422_2325)
        XCTAssertEqual(fnv1a("a"), 0xAF63_DC4C_8601_EC8C)
    }

    func testFailureCarriesCaseIndexSeedAndStopsTheLoop() {
        var executed = 0
        let failure = forAll("runner.fail", environment: plain) { _, index in
            executed += 1
            return index >= 7 ? "detail text" : nil
        }
        XCTAssertEqual(executed, 8)
        XCTAssertEqual(failure?.property, "runner.fail")
        XCTAssertEqual(failure?.caseIndex, 7)
        XCTAssertEqual(failure?.seed, caseSeed(baseSeed: 0x1D00_0001, name: "runner.fail", caseIndex: 7))
        XCTAssertEqual(failure?.detail, "detail text")
        XCTAssertEqual(failure?.description, "runner.fail case 7 seed \(failure!.seed): detail text")
    }

    func testReplayOfOneSeedDrawsTheSameValues() {
        var failingDraw: UInt64 = 0
        let failure = forAll("runner.replay", environment: plain) { rng, index in
            let value = rng.next()
            if index == 3 { failingDraw = value; return "x" }
            return nil
        }
        let seed = try! XCTUnwrap(failure?.seed)
        var cases = 0
        var replayed: UInt64 = 0
        let again = forAll("runner.replay", environment: PropertyEnvironment(seed: seed)) { rng, _ in
            cases += 1
            replayed = rng.next()
            return "x"
        }
        XCTAssertEqual(cases, 1)
        XCTAssertEqual(replayed, failingDraw)
        XCTAssertEqual(again?.seed, seed)
    }

    func testIterationOverrideAndInvalidValuesFallBack() {
        var count = 0
        _ = forAll("runner.count", iterations: 10, environment: PropertyEnvironment(iterations: 3)) { _, _ in count += 1; return nil }
        XCTAssertEqual(count, 3)

        count = 0
        _ = forAll("runner.count", environment: plain) { _, _ in count += 1; return nil }
        XCTAssertEqual(count, PropertyEnvironment.defaultIterations)

        for bad in ["", "abc", "0", "-5", "1.5"] {
            let environment = PropertyEnvironment(rawSeed: nil, rawIterations: bad)
            XCTAssertNil(environment.iterations, bad)
            XCTAssertEqual(environment.warnings.count, 1, bad)
        }
        XCTAssertEqual(PropertyEnvironment(rawSeed: nil, rawIterations: " 12 ").iterations, 12)
        XCTAssertEqual(PropertyEnvironment(rawSeed: "42", rawIterations: nil).seed, 42)
        XCTAssertEqual(PropertyEnvironment(rawSeed: "0xFF", rawIterations: nil).seed, 255)
        let bad = PropertyEnvironment(rawSeed: "nope", rawIterations: nil)
        XCTAssertNil(bad.seed)
        XCTAssertEqual(bad.warnings.count, 1)
    }

    func testGrowingSizeStartsSmallAndSaturates() {
        XCTAssertEqual(growingSize(caseIndex: 0, minimum: 2, maximum: 50), 2)
        XCTAssertEqual(growingSize(caseIndex: 199, minimum: 2, maximum: 50), 50)
        XCTAssertEqual(growingSize(caseIndex: 5000, minimum: 2, maximum: 50), 50)
        XCTAssertEqual(growingSize(caseIndex: 10, minimum: 5, maximum: 5), 5)
    }

    /// Outputs of the generator that existed in `IndooroNavigationTestKit` before the move (computed from its
    /// algorithm); the sequence must never change because seeded tests depend on it.
    func testSplitMix64SequenceIsUnchanged() {
        let expected: [UInt64: [UInt64]] = [
            0: [0xe220a8397b1dcdaf, 0x6e789e6aa1b965f4, 0x06c45d188009454f, 0xf88bb8a8724c81ec,
                0x1b39896a51a8749b, 0x53cb9f0c747ea2ea, 0x2c829abe1f4532e1, 0xc584133ac916ab3c],
            42: [0xbdd732262feb6e95, 0x28efe333b266f103, 0x47526757130f9f52, 0x581ce1ff0e4ae394,
                 0x09bc585a244823f2, 0xde4431fa3c80db06, 0x37e9671c45376d5d, 0xccf635ee9e9e2fa4],
        ]
        for (seed, values) in expected {
            var rng = SplitMix64(seed: seed)
            XCTAssertEqual((0..<8).map { _ in rng.next() }, values, "seed \(seed)")
        }
    }

    func testGeneratorsAreDeterministicAndRespectBounds() {
        var a = SplitMix64(seed: 9)
        var b = SplitMix64(seed: 9)
        XCTAssertEqual(randomUnicodeString(&a, maxLength: 40), randomUnicodeString(&b, maxLength: 40))
        XCTAssertEqual(randomUUID(&a), randomUUID(&b))
        XCTAssertEqual(a.shuffle(Array(0..<20)), b.shuffle(Array(0..<20)))
        var rng = SplitMix64(seed: 1)
        for _ in 0..<500 {
            let value = rng.nextInt(in: -3...4)
            XCTAssertTrue((-3...4).contains(value))
            XCTAssertLessThanOrEqual(randomUnicodeString(&rng, maxLength: 12).unicodeScalars.count, 12)
        }
        XCTAssertEqual(rng.shuffle(Array(0..<30)).sorted(), Array(0..<30))
        let line = randomPolyline(&rng, count: 6)
        XCTAssertEqual(line.count, 6)
        for index in 1..<line.count {
            let delta = line[index] - line[index - 1]
            XCTAssertGreaterThanOrEqual((delta.x * delta.x + delta.y * delta.y).squareRoot(), 0.05)
        }
    }

    func testJSONMutatorOperations() {
        var rng = SplitMix64(seed: 3)
        let text = "{\"type\":\"sync\",\"t\":1}\n{\"type\":\"scan\",\"t\":2}\n"
        let bytes = Array(text.utf8)
        for _ in 0..<50 {
            XCTAssertEqual(JSONMutator.flipByte(bytes, &rng).count, bytes.count)
            XCTAssertLessThan(JSONMutator.truncate(bytes, &rng).count, bytes.count)
        }
        XCTAssertNotEqual(JSONMutator.flipByte(bytes, &rng), bytes)
        XCTAssertEqual(JSONMutator.duplicateLine(text, &rng).components(separatedBy: "\n").count, 4)
        XCTAssertEqual(JSONMutator.swapLines(text, &rng).components(separatedBy: "\n").sorted(), text.components(separatedBy: "\n").sorted())
        XCTAssertTrue(JSONMutator.swapTypeToken(text, &rng).contains("\"type\":\""))
        XCTAssertGreaterThan(JSONMutator.injectControl(text, &rng).count, text.count - 1)
        XCTAssertEqual(JSONMutator.nestingBomb(depth: 3), "[[[]]]")
        XCTAssertGreaterThanOrEqual(JSONMutator.repeatLine("abc", toBytes: 10).utf8.count, 10)
        XCTAssertFalse(JSONMutator.repeatLine("abc", toBytes: 10).contains("\n"))
    }
}
