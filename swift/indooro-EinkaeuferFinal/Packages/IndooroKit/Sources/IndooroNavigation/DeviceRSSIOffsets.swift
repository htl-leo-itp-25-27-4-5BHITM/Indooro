import Foundation

/// Errors of the device offset table. `invalid` always names the offending field.
public enum DeviceRSSIOffsetError: Error, Equatable, CustomStringConvertible {
    case invalid(field: String, reason: String)
    case noEntryForReference(String)

    public var description: String {
        switch self {
        case .invalid(let field, let reason): return "device offset table: field '\(field)': \(reason)"
        case .noEntryForReference(let receiver): return "device offset table: noEntryForReference: no entry for '\(receiver)'"
        }
    }
}

/// One receiver and measurement source. `offsetDb` is how many dB the receiver reads higher than the reference
/// receiver for the same beacon and place (`rssi_receiver ~ rssi_reference + offsetDb`); the correction is
/// `rssi - offsetDb`.
public struct DeviceRSSIOffsetEntry: Codable, Equatable, Sendable {
    public var receiver: String
    public var source: MeasurementSourceKind
    public var offsetDb: Double
    public var sigmaDb: Double
    public var standardErrorDb: Double
    public var pairs: Int
    public var beacons: Int
    public var cells: Int

    public init(
        receiver: String, source: MeasurementSourceKind, offsetDb: Double, sigmaDb: Double, standardErrorDb: Double,
        pairs: Int, beacons: Int, cells: Int
    ) {
        self.receiver = receiver
        self.source = source
        self.offsetDb = offsetDb
        self.sigmaDb = sigmaDb
        self.standardErrorDb = standardErrorDb
        self.pairs = pairs
        self.beacons = beacons
        self.cells = cells
    }
}

/// Format `indooro-device-rssi-offsets/1`: per-receiver RSSI offsets against one reference receiver, with one
/// table-wide origin. Foundation only. A table with origin `simulated` or `external` is never a measurement.
public struct DeviceRSSIOffsetTable: Equatable {
    public static let schema = "indooro-device-rssi-offsets/1"
    public static let maxAbsOffsetDb = 30.0
    public static let maxNotesLength = 200

    public var origin: RecordingOrigin
    public var reference: String
    public var notes: String?
    public var entries: [DeviceRSSIOffsetEntry]

    public init(origin: RecordingOrigin, reference: String, notes: String? = nil, entries: [DeviceRSSIOffsetEntry]) {
        self.origin = origin
        self.reference = reference
        self.notes = notes
        self.entries = entries
    }

    // MARK: Lookup

    /// Offset of `receiver` for `source`, `nil` without an entry (the caller then applies no correction).
    public func offset(receiver: String, source: MeasurementSourceKind) -> Double? {
        entries.first { $0.receiver == receiver && $0.source == source }?.offsetDb
    }

    /// The app accepts only tables that come from real measurements (design D4).
    public static func acceptedForApp(_ table: DeviceRSSIOffsetTable) -> DeviceRSSIOffsetTable? {
        table.origin == .measured ? table : nil
    }

    // MARK: Validation

    public static func isValidName(_ text: String) -> Bool {
        guard (1...32).contains(text.utf8.count) else { return false }
        return text.unicodeScalars.allSatisfy { scalar in
            (0x30...0x39).contains(scalar.value) || (0x41...0x5A).contains(scalar.value)
                || (0x61...0x7A).contains(scalar.value) || scalar == "," || scalar == "_" || scalar == "-"
        }
    }

    private static func fail(_ field: String, _ reason: String) -> DeviceRSSIOffsetError {
        .invalid(field: field, reason: reason)
    }

    /// Checks every rule of the format; throws `DeviceRSSIOffsetError.invalid` naming the field.
    public func validate() throws {
        guard origin != .unknown else { throw Self.fail("origin", "must be measured, external or simulated, not unknown") }
        guard Self.isValidName(reference) else { throw Self.fail("reference", "must match ^[A-Za-z0-9,_-]{1,32}$") }
        if let notes {
            let printable = notes.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7F }
            guard notes.count <= Self.maxNotesLength, printable else {
                throw Self.fail("notes", "at most \(Self.maxNotesLength) printable characters")
            }
        }
        var seen = Set<String>()
        for entry in entries {
            guard Self.isValidName(entry.receiver) else { throw Self.fail("receiver", "'\(entry.receiver)' must match ^[A-Za-z0-9,_-]{1,32}$") }
            guard entry.offsetDb.isFinite else { throw Self.fail("offsetDb", "must be finite") }
            guard entry.sigmaDb.isFinite else { throw Self.fail("sigmaDb", "must be finite") }
            guard entry.standardErrorDb.isFinite else { throw Self.fail("standardErrorDb", "must be finite") }
            guard abs(entry.offsetDb) <= Self.maxAbsOffsetDb else {
                throw Self.fail("offsetDb", "|\(entry.offsetDb)| exceeds \(Self.maxAbsOffsetDb) dB")
            }
            guard entry.sigmaDb >= 0 else { throw Self.fail("sigmaDb", "must not be negative") }
            guard entry.standardErrorDb >= 0 else { throw Self.fail("standardErrorDb", "must not be negative") }
            guard entry.pairs >= 0 else { throw Self.fail("pairs", "must not be negative") }
            guard entry.beacons >= 0 else { throw Self.fail("beacons", "must not be negative") }
            guard entry.cells >= 0 else { throw Self.fail("cells", "must not be negative") }
            guard seen.insert("\(entry.receiver)\u{0}\(entry.source.rawValue)").inserted else {
                throw Self.fail("entries", "duplicate entry for receiver '\(entry.receiver)' and source '\(entry.source.rawValue)'")
            }
            if entry.receiver == reference, Self.rounded(entry.offsetDb) != 0 {
                throw Self.fail("entries", "the reference receiver '\(reference)' must have offset 0")
            }
        }
    }

    // MARK: Encoding

    static func rounded(_ value: Double) -> Double {
        ((value * 100).rounded() / 100) + 0.0   // + 0.0 turns -0.0 into 0.0
    }

    /// Deterministic JSON: sorted entries and keys, numbers rounded to 0.01, one trailing newline.
    public func encoded() throws -> Data {
        try validate()
        let sorted = entries.sorted { ($0.receiver, $0.source.rawValue) < ($1.receiver, $1.source.rawValue) }
        var object: [String: Any] = [
            "schema": Self.schema,
            "origin": origin.rawValue,
            "reference": reference,
            "entries": sorted.map { entry -> [String: Any] in
                [
                    "receiver": entry.receiver,
                    "source": entry.source.rawValue,
                    "offsetDb": Self.rounded(entry.offsetDb),
                    "sigmaDb": Self.rounded(entry.sigmaDb),
                    "standardErrorDb": Self.rounded(entry.standardErrorDb),
                    "pairs": entry.pairs,
                    "beacons": entry.beacons,
                    "cells": entry.cells,
                ]
            },
        ]
        if let notes { object["notes"] = notes }
        let data = try JSONSerialization.data(
            withJSONObject: object, options: [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        )
        return data + Data("\n".utf8)
    }

    // MARK: Decoding

    private static let topKeys: Set<String> = ["schema", "origin", "reference", "notes", "entries"]
    private static let entryKeys: Set<String> = [
        "receiver", "source", "offsetDb", "sigmaDb", "standardErrorDb", "pairs", "beacons", "cells",
    ]

    private static func string(_ object: [String: Any], _ key: String) throws -> String {
        guard let raw = object[key] else { throw fail(key, "missing") }
        guard let value = raw as? String else { throw fail(key, "must be a string") }
        return value
    }

    private static func isBool(_ value: Any) -> Bool {
        #if canImport(Darwin)
        return CFGetTypeID(value as CFTypeRef) == CFBooleanGetTypeID()
        #else
        return value is Bool && !(value is Int) && !(value is Double)
        #endif
    }

    private static func number(_ object: [String: Any], _ key: String) throws -> Double {
        guard let raw = object[key] else { throw fail(key, "missing") }
        guard !(raw is String), !isBool(raw), let number = raw as? NSNumber else { throw fail(key, "must be a number") }
        let value = number.doubleValue
        guard value.isFinite else { throw fail(key, "must be finite") }
        return value
    }

    private static func count(_ object: [String: Any], _ key: String) throws -> Int {
        let value = try number(object, key)
        guard value == value.rounded(), abs(value) < 1e12 else { throw fail(key, "must be an integer") }
        return Int(value)
    }

    /// Strict decoder: wrong schema, unknown keys, missing fields and every rule of `validate()` throw with the
    /// field name.
    public static func decode(_ data: Data) throws -> DeviceRSSIOffsetTable {
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw fail("document", "not valid JSON")
        }
        guard let object = parsed as? [String: Any] else { throw fail("document", "must be a JSON object") }
        for key in object.keys.sorted() where !topKeys.contains(key) { throw fail(key, "unknown key") }
        guard try string(object, "schema") == schema else { throw fail("schema", "must be \(schema)") }
        let originText = try string(object, "origin")
        guard let origin = RecordingOrigin(rawValue: originText), origin != .unknown else {
            throw fail("origin", "'\(originText)' is not measured, external or simulated")
        }
        let reference = try string(object, "reference")
        var notes: String?
        if object["notes"] != nil { notes = try string(object, "notes") }
        guard let rawEntries = object["entries"] as? [Any] else { throw fail("entries", "must be an array") }
        var entries: [DeviceRSSIOffsetEntry] = []
        for raw in rawEntries {
            guard let item = raw as? [String: Any] else { throw fail("entries", "each entry must be an object") }
            for key in item.keys.sorted() where !entryKeys.contains(key) { throw fail(key, "unknown key") }
            let sourceText = try string(item, "source")
            guard let source = MeasurementSourceKind(rawValue: sourceText) else {
                throw fail("source", "'\(sourceText)' is not rssi or ranging")
            }
            entries.append(DeviceRSSIOffsetEntry(
                receiver: try string(item, "receiver"), source: source,
                offsetDb: try number(item, "offsetDb"), sigmaDb: try number(item, "sigmaDb"),
                standardErrorDb: try number(item, "standardErrorDb"),
                pairs: try count(item, "pairs"), beacons: try count(item, "beacons"), cells: try count(item, "cells")
            ))
        }
        let table = DeviceRSSIOffsetTable(origin: origin, reference: reference, notes: notes, entries: entries)
        try table.validate()
        return table
    }

    // MARK: Rebase

    /// Table with another reference receiver: `offset'(r) = offset(r) - offset(newReference)`. Needs an entry for
    /// the new reference for every source that has entries. Uncertainties (`sigmaDb`, `standardErrorDb`) of a
    /// moved entry add in quadrature with those of the new reference's entry; counts take the smaller value. The
    /// old reference receives an entry with the new reference's uncertainty and counts.
    public func rebased(to newReference: String) throws -> DeviceRSSIOffsetTable {
        guard Self.isValidName(newReference) else { throw Self.fail("reference", "must match ^[A-Za-z0-9,_-]{1,32}$") }
        if newReference == reference { return self }
        var result: [DeviceRSSIOffsetEntry] = []
        let sources = Set(entries.map(\.source))
        for source in sources.sorted(by: { $0.rawValue < $1.rawValue }) {
            guard let pivot = entries.first(where: { $0.receiver == newReference && $0.source == source }) else {
                throw DeviceRSSIOffsetError.noEntryForReference(newReference)
            }
            for entry in entries where entry.source == source && entry.receiver != newReference && entry.receiver != reference {
                var moved = entry
                moved.offsetDb = entry.offsetDb - pivot.offsetDb
                moved.sigmaDb = (entry.sigmaDb * entry.sigmaDb + pivot.sigmaDb * pivot.sigmaDb).squareRoot()
                moved.standardErrorDb = (entry.standardErrorDb * entry.standardErrorDb
                    + pivot.standardErrorDb * pivot.standardErrorDb).squareRoot()
                moved.pairs = min(entry.pairs, pivot.pairs)
                moved.beacons = min(entry.beacons, pivot.beacons)
                moved.cells = min(entry.cells, pivot.cells)
                result.append(moved)
            }
            result.append(DeviceRSSIOffsetEntry(
                receiver: newReference, source: source, offsetDb: 0, sigmaDb: 0, standardErrorDb: 0,
                pairs: 0, beacons: 0, cells: 0
            ))
            result.append(DeviceRSSIOffsetEntry(
                receiver: reference, source: source, offsetDb: -pivot.offsetDb + 0.0,
                sigmaDb: pivot.sigmaDb, standardErrorDb: pivot.standardErrorDb,
                pairs: pivot.pairs, beacons: pivot.beacons, cells: pivot.cells
            ))
        }
        let rebased = DeviceRSSIOffsetTable(origin: origin, reference: newReference, notes: notes, entries: result)
        try rebased.validate()
        return rebased
    }
}
