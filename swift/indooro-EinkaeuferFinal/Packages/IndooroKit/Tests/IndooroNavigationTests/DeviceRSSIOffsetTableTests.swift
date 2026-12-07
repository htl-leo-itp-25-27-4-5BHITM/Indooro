import Foundation
import XCTest
@testable import IndooroNavigation

/// Format `indooro-device-rssi-offsets/1` (requirements "Device offset table format" and "Offset sign and
/// rebasing" of device-rssi-calibration). Every table in this file is built in memory (origin `simulated`);
/// none of the numbers is a measurement.
final class DeviceRSSIOffsetTableTests: XCTestCase {
    private func row(
        _ receiver: String, _ offset: Double,
        sigma: Double = 0, se: Double = 0, pairs: Int = 0, beacons: Int = 0, cells: Int = 0
    ) -> DeviceRSSIOffsetEntry {
        row(receiver, .ranging, offset, sigma: sigma, se: se, pairs: pairs, beacons: beacons, cells: cells)
    }

    private func row(
        _ receiver: String, _ source: MeasurementSourceKind, _ offset: Double,
        sigma: Double = 0, se: Double = 0, pairs: Int = 0, beacons: Int = 0, cells: Int = 0
    ) -> DeviceRSSIOffsetEntry {
        DeviceRSSIOffsetEntry(
            receiver: receiver, source: source, offsetDb: offset, sigmaDb: sigma, standardErrorDb: se,
            pairs: pairs, beacons: beacons, cells: cells
        )
    }

    private func table(
        origin: RecordingOrigin = .simulated, reference: String = "iPhone14,5", notes: String? = nil,
        entries: [DeviceRSSIOffsetEntry]? = nil
    ) -> DeviceRSSIOffsetTable {
        DeviceRSSIOffsetTable(
            origin: origin, reference: reference, notes: notes,
            entries: entries ?? [
                row("iPhone15,3", -8, sigma: 1.2, se: 0.1, pairs: 212, beacons: 4, cells: 38),
                row("iPhone14,5", 0),
            ]
        )
    }

    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func assertRejected(_ data: Data, field: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try DeviceRSSIOffsetTable.decode(data), file: file, line: line) { error in
            guard case DeviceRSSIOffsetError.invalid(let named, _) = error else {
                return XCTFail("unexpected error \(error)", file: file, line: line)
            }
            XCTAssertEqual(named, field, file: file, line: line)
            XCTAssertTrue("\(error)".contains(field), file: file, line: line)
        }
    }

    // MARK: Round trip

    func testRoundTripIsByteIdentical() throws {
        let original = table()
        let first = try original.encoded()
        let decoded = try DeviceRSSIOffsetTable.decode(first)
        let second = try decoded.encoded()
        XCTAssertEqual(first, second)
        // Entries come out sorted by (receiver, source), so the decoded table is the sorted original.
        XCTAssertEqual(decoded.entries.map(\.receiver), ["iPhone14,5", "iPhone15,3"])
        XCTAssertEqual(decoded.offset(receiver: "iPhone15,3", source: .ranging), -8.0)
        XCTAssertEqual(decoded.origin, .simulated)
        XCTAssertEqual(decoded.reference, "iPhone14,5")
        XCTAssertEqual(try DeviceRSSIOffsetTable.decode(second), decoded)
    }

    func testEncodingIsSortedAndRoundedToHundredths() throws {
        let messy = table(entries: [
            row("iPhone15,3", .rssi, -8.123456, sigma: 1.2349, se: 0.005, pairs: 3, beacons: 3, cells: 8),
            row("iPhone15,3", .ranging, 2.5),
            row("iPhone13,1", .ranging, -0.001),
        ])
        let data = try messy.encoded()
        let decoded = try DeviceRSSIOffsetTable.decode(data)
        XCTAssertEqual(decoded.entries.map { "\($0.receiver)/\($0.source.rawValue)" },
                       ["iPhone13,1/ranging", "iPhone15,3/ranging", "iPhone15,3/rssi"])
        let rssi = decoded.entries[2]
        XCTAssertEqual(rssi.offsetDb, -8.12)
        XCTAssertEqual(rssi.sigmaDb, 1.23)
        XCTAssertEqual(rssi.standardErrorDb, 0.01)
        // A tiny negative value must not print as "-0".
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("-0,") || text.contains("-0\n") || text.contains("-0.0"))
        XCTAssertTrue(text.hasSuffix("\n"))
        // sorted keys: "cells" is the first key of an entry
        let firstEntry = try XCTUnwrap(text.range(of: "\"cells\""))
        let offset = try XCTUnwrap(text.range(of: "\"offsetDb\""))
        XCTAssertLessThan(firstEntry.lowerBound, offset.lowerBound)
    }

    func testEncodedTableUsesTheSchemaConstant() throws {
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: try table().encoded()) as? [String: Any])
        XCTAssertEqual(object["schema"] as? String, "indooro-device-rssi-offsets/1")
        XCTAssertEqual(object["origin"] as? String, "simulated")
        XCTAssertNil(object["notes"])
    }

    // MARK: Rejections

    private func base(
        origin: String? = "\"simulated\"", reference: String = "\"iPhone14,5\"", notes: String? = nil,
        entries: String = "[{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"offsetDb\":-8,\"sigmaDb\":1,\"standardErrorDb\":0.1,\"pairs\":40,\"beacons\":4,\"cells\":10}]",
        schema: String = "\"indooro-device-rssi-offsets/1\"", extra: String = ""
    ) -> Data {
        var parts = ["\"schema\":\(schema)", "\"reference\":\(reference)", "\"entries\":\(entries)"]
        if let origin { parts.append("\"origin\":\(origin)") }
        if let notes { parts.append("\"notes\":\(notes)") }
        if !extra.isEmpty { parts.append(extra) }
        return json("{" + parts.joined(separator: ",") + "}")
    }

    func testValidMinimalDocumentDecodes() throws {
        let decoded = try DeviceRSSIOffsetTable.decode(base())
        XCTAssertEqual(decoded.entries.count, 1)
    }

    func testOriginUnknownMissingAndForeignAreRejected() {
        assertRejected(base(origin: "\"unknown\""), field: "origin")
        assertRejected(base(origin: nil), field: "origin")
        assertRejected(base(origin: "\"field\""), field: "origin")
        assertRejected(base(origin: "5"), field: "origin")
    }

    func testOffsetAbove30IsRejected() {
        let entries = "[{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"offsetDb\":31,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}]"
        assertRejected(base(entries: entries), field: "offsetDb")
        let negative = entries.replacingOccurrences(of: "\"offsetDb\":31", with: "\"offsetDb\":-30.5")
        assertRejected(base(entries: negative), field: "offsetDb")
        let edge = entries.replacingOccurrences(of: "\"offsetDb\":31", with: "\"offsetDb\":-30")
        XCTAssertNoThrow(try DeviceRSSIOffsetTable.decode(base(entries: edge)))
    }

    func testDuplicateKeyIsRejected() {
        let one = "{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"offsetDb\":-8,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}"
        assertRejected(base(entries: "[\(one),\(one)]"), field: "entries")
        // Same receiver, other source is fine.
        let other = one.replacingOccurrences(of: "ranging", with: "rssi")
        XCTAssertNoThrow(try DeviceRSSIOffsetTable.decode(base(entries: "[\(one),\(other)]")))
    }

    func testMisspelledAndUnknownKeysAreRejectedByName() {
        let typo = "[{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"offsetdb\":-8,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}]"
        assertRejected(base(entries: typo), field: "offsetdb")
        assertRejected(base(extra: "\"comment\":\"x\""), field: "comment")
    }

    func testReferenceEntryMustBeZero() {
        let entries = "[{\"receiver\":\"iPhone14,5\",\"source\":\"ranging\",\"offsetDb\":1.0,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":0,\"beacons\":0,\"cells\":0}]"
        assertRejected(base(entries: entries), field: "entries")
    }

    func testSchemaAndNamesAreChecked() {
        assertRejected(base(schema: "\"indooro-device-rssi-offsets/2\""), field: "schema")
        assertRejected(base(reference: "\"iPhone 14\""), field: "reference")
        assertRejected(base(reference: "\"\""), field: "reference")
        assertRejected(base(reference: "\"\(String(repeating: "a", count: 33))\""), field: "reference")
        let badReceiver = "[{\"receiver\":\"a b\",\"source\":\"ranging\",\"offsetDb\":-8,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}]"
        assertRejected(base(entries: badReceiver), field: "receiver")
        let badSource = "[{\"receiver\":\"iPhone15,3\",\"source\":\"beep\",\"offsetDb\":-8,\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}]"
        assertRejected(base(entries: badSource), field: "source")
    }

    func testNegativeSigmaAndCountsAreRejected() {
        let template = "[{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"offsetDb\":-8,\"sigmaDb\":SIGMA,\"standardErrorDb\":SE,\"pairs\":PAIRS,\"beacons\":1,\"cells\":1}]"
        func entries(sigma: String = "0", se: String = "0", pairs: String = "1") -> String {
            template.replacingOccurrences(of: "SIGMA", with: sigma).replacingOccurrences(of: "SE", with: se)
                .replacingOccurrences(of: "PAIRS", with: pairs)
        }
        assertRejected(base(entries: entries(sigma: "-0.5")), field: "sigmaDb")
        assertRejected(base(entries: entries(se: "-0.01")), field: "standardErrorDb")
        assertRejected(base(entries: entries(pairs: "-1")), field: "pairs")
        assertRejected(base(entries: entries(pairs: "1.5")), field: "pairs")
        assertRejected(base(entries: entries(pairs: "\"3\"")), field: "pairs")
    }

    func testMissingFieldIsRejectedByName() {
        let missing = "[{\"receiver\":\"iPhone15,3\",\"source\":\"ranging\",\"sigmaDb\":0,\"standardErrorDb\":0,\"pairs\":1,\"beacons\":1,\"cells\":1}]"
        assertRejected(base(entries: missing), field: "offsetDb")
    }

    func testNotesAreLimited() {
        assertRejected(base(notes: "\"\(String(repeating: "x", count: 201))\""), field: "notes")
        assertRejected(base(notes: "\"line\\nbreak\""), field: "notes")
        XCTAssertNoThrow(try DeviceRSSIOffsetTable.decode(base(notes: "\"\(String(repeating: "x", count: 200))\"")))
    }

    func testNotJSONIsRejected() {
        XCTAssertThrowsError(try DeviceRSSIOffsetTable.decode(json("not json")))
        XCTAssertThrowsError(try DeviceRSSIOffsetTable.decode(json("[]")))
    }

    func testNonFiniteNumbersAreRejectedOnEncoding() {
        for bad in [Double.nan, .infinity] {
            let broken = table(entries: [row("iPhone15,3", bad)])
            XCTAssertThrowsError(try broken.encoded()) { error in
                guard case DeviceRSSIOffsetError.invalid(let field, _) = error else { return XCTFail("\(error)") }
                XCTAssertEqual(field, "offsetDb")
            }
        }
        let sigma = table(entries: [row("iPhone15,3", 1, sigma: .nan)])
        XCTAssertThrowsError(try sigma.encoded())
    }

    func testUnknownOriginCannotBeEncoded() {
        XCTAssertThrowsError(try table(origin: .unknown).encoded()) { error in
            guard case DeviceRSSIOffsetError.invalid(let field, _) = error else { return XCTFail("\(error)") }
            XCTAssertEqual(field, "origin")
        }
    }

    // MARK: Lookup and sign

    func testLookupOfAbsentReceiverAndSource() {
        let t = table()
        XCTAssertNil(t.offset(receiver: "iPhone99,9", source: .ranging))
        XCTAssertNil(t.offset(receiver: "iPhone15,3", source: .rssi))
        XCTAssertEqual(t.offset(receiver: "iPhone15,3", source: .ranging), -8.0)
        XCTAssertEqual(t.offset(receiver: "iPhone14,5", source: .ranging), 0.0)
    }

    // MARK: Rebase

    func testRebaseToAnotherReference() throws {
        let t = DeviceRSSIOffsetTable(origin: .simulated, reference: "A", entries: [
            row("B", -8, sigma: 1, se: 0.1, pairs: 40, beacons: 4, cells: 10),
            row("C", 4, sigma: 2, se: 0.2, pairs: 60, beacons: 5, cells: 12),
        ])
        let rebased = try t.rebased(to: "B")
        XCTAssertEqual(rebased.reference, "B")
        XCTAssertEqual(rebased.origin, .simulated)
        XCTAssertEqual(rebased.offset(receiver: "A", source: .ranging), 8.0)
        XCTAssertEqual(rebased.offset(receiver: "B", source: .ranging), 0.0)
        XCTAssertEqual(rebased.offset(receiver: "C", source: .ranging), 12.0)
        // Uncertainties of a rebased entry add in quadrature; the old reference inherits the new reference's.
        let c = try XCTUnwrap(rebased.entries.first { $0.receiver == "C" })
        XCTAssertEqual(c.sigmaDb, (1.0 + 4.0).squareRoot(), accuracy: 1e-12)
        XCTAssertEqual(c.pairs, 40)
        let a = try XCTUnwrap(rebased.entries.first { $0.receiver == "A" })
        XCTAssertEqual(a.sigmaDb, 1.0)
        XCTAssertEqual(a.pairs, 40)
        // The result is a valid table.
        XCTAssertNoThrow(try rebased.encoded())
    }

    func testRebaseToCurrentReferenceIsIdentity() throws {
        let t = table()
        XCTAssertEqual(try t.rebased(to: "iPhone14,5"), t)
    }

    func testRebaseWithoutEntryForNewReferenceFails() {
        let t = DeviceRSSIOffsetTable(origin: .simulated, reference: "A", entries: [
            row("B", -8), row("C", 4),
        ])
        XCTAssertThrowsError(try t.rebased(to: "D")) { error in
            XCTAssertEqual(error as? DeviceRSSIOffsetError, .noEntryForReference("D"))
        }
    }

    func testRebaseFailsWhenOneSourceHasNoEntryForTheNewReference() {
        let t = DeviceRSSIOffsetTable(origin: .simulated, reference: "A", entries: [
            row("B", .ranging, -8), row("C", .ranging, 4), row("C", .rssi, 1),
        ])
        XCTAssertThrowsError(try t.rebased(to: "B"))
    }

    func testRebaseKeepsTableValidWhenReferenceHasEntry() throws {
        let t = table()   // has reference entry with offset 0 and an entry for iPhone15,3
        let rebased = try t.rebased(to: "iPhone15,3")
        XCTAssertEqual(rebased.offset(receiver: "iPhone14,5", source: .ranging), 8.0)
        XCTAssertEqual(rebased.offset(receiver: "iPhone15,3", source: .ranging), 0.0)
        XCTAssertEqual(rebased.entries.count, 2)
    }

    // MARK: App acceptance

    func testAcceptedForAppOnlyForMeasured() {
        XCTAssertNil(DeviceRSSIOffsetTable.acceptedForApp(table(origin: .simulated)))
        XCTAssertNil(DeviceRSSIOffsetTable.acceptedForApp(table(origin: .external)))
        XCTAssertNil(DeviceRSSIOffsetTable.acceptedForApp(table(origin: .unknown)))
        let measured = table(origin: .measured)
        XCTAssertEqual(DeviceRSSIOffsetTable.acceptedForApp(measured), measured)
    }
}
