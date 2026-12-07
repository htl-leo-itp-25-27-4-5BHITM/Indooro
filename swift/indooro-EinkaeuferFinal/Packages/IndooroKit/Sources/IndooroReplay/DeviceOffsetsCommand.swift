import Foundation
import IndooroNavigation

/// The logic of `indooro-device-offsets` (`fit`, `check`, `rebase`), separated from `main.swift` so that it can be
/// tested without a process. Exit codes: 0 done, 2 invalid input or arguments (the text names the cause),
/// 3 `fit` produced no entry.
public enum DeviceOffsetsCommand {
    public static let usage = """
    Usage:
      indooro-device-offsets fit --reference <receiver> --out <table.json> [--notes <text>] <recording.jsonl>...
      indooro-device-offsets check <table.json>
      indooro-device-offsets rebase --to <receiver> --out <table.json> <table.json>

    fit      estimates the RSSI offset of every receiver against the reference receiver from recordings of both
             at the same places (paired cell medians, no path loss model). All recordings need a session line
             with receiver or deviceModel and the same explicit origin (measured, external or simulated); a
             legacy /2 recording or mixed origins are refused. The table gets the origin of the recordings.
    check    validates a table and prints origin, reference and entries.
    rebase   moves a table to another reference receiver (needs an entry for it).

    offsetDb means: the receiver reads offsetDb dB higher than the reference for the same beacon and place.
    A table with origin simulated or external is not a measurement of any phone.
    Exit codes: 0 done, 2 invalid input or arguments, 3 fit produced no entry.
    """

    public static func run(arguments: [String]) -> (exitCode: Int32, stdout: String) {
        guard let command = arguments.first else { return (2, usage + "\n") }
        let rest = Array(arguments.dropFirst())
        switch command {
        case "--help", "-h", "help": return (0, usage + "\n")
        case "fit": return fit(rest)
        case "check": return check(rest)
        case "rebase": return rebase(rest)
        default: return (2, "Unknown command \(command)\n\n\(usage)\n")
        }
    }

    // MARK: Argument parsing

    private struct Parsed {
        var options: [String: String] = [:]
        var positional: [String] = []
    }

    private static func parse(_ arguments: [String], options allowed: Set<String>) -> (Parsed?, String?) {
        var parsed = Parsed()
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            if argument.hasPrefix("--") {
                guard allowed.contains(argument) else { return (nil, "Unknown option \(argument)") }
                guard index + 1 < arguments.count else { return (nil, "Missing value for \(argument)") }
                parsed.options[argument] = arguments[index + 1]
                index += 2
            } else {
                parsed.positional.append(argument)
                index += 1
            }
        }
        return (parsed, nil)
    }

    private static func fail(_ message: String) -> (exitCode: Int32, stdout: String) {
        (2, "Error: \(message)\n")
    }

    private static func number(_ value: Double) -> String { String(format: "%.2f", value) }

    private static func line(_ entry: DeviceRSSIOffsetEntry) -> String {
        "  \(entry.receiver) \(entry.source.rawValue): offset \(number(entry.offsetDb)) dB, spread \(number(entry.sigmaDb)) dB, "
            + "standard error \(number(entry.standardErrorDb)) dB, pairs \(entry.pairs), beacons \(entry.beacons), cells \(entry.cells)"
    }

    private static func read(_ table: String) -> (DeviceRSSIOffsetTable?, String?) {
        do {
            return (try DeviceRSSIOffsetTable.decode(Data(contentsOf: URL(fileURLWithPath: table))), nil)
        } catch let error as DeviceRSSIOffsetError {
            return (nil, "\(table): \(error)")
        } catch {
            return (nil, "\(table): not readable (\(error.localizedDescription))")
        }
    }

    private static func write(_ table: DeviceRSSIOffsetTable, to path: String) throws {
        try table.encoded().write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    // MARK: fit

    private static func fit(_ arguments: [String]) -> (exitCode: Int32, stdout: String) {
        let (parsedOrNil, problem) = parse(arguments, options: ["--reference", "--out", "--notes"])
        if let problem { return fail(problem) }
        guard let parsed = parsedOrNil else { return fail("invalid arguments") }
        guard let reference = parsed.options["--reference"] else { return fail("fit needs --reference <receiver>") }
        guard DeviceRSSIOffsetTable.isValidName(reference) else {
            return fail("--reference must match ^[A-Za-z0-9,_-]{1,32}$")
        }
        guard let out = parsed.options["--out"] else { return fail("fit needs --out <table.json>") }
        guard !parsed.positional.isEmpty else { return fail("fit needs at least one recording") }
        if let notes = parsed.options["--notes"] {
            let probe = DeviceRSSIOffsetTable(origin: .simulated, reference: reference, notes: notes, entries: [])
            do { try probe.validate() } catch { return fail("\(error)") }
        }

        var inputs: [DeviceOffsetInput] = []
        for file in parsed.positional {
            let url = URL(fileURLWithPath: file)
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                inputs.append(DeviceOffsetInput(name: url.lastPathComponent, lines: try NavigationRecordLine.parse(jsonl: text)))
            } catch {
                return fail("\(file): not readable or not a recording (\(error.localizedDescription))")
            }
        }

        let result: DeviceOffsetFit
        do {
            result = try DeviceRSSIOffsetEstimator.fit(inputs, reference: reference)
        } catch let error as DeviceRSSIOffsetFitError {
            return fail("\(error)")
        } catch {
            return fail("\(error)")
        }

        var table = result.table
        table.notes = parsed.options["--notes"]
        var out_: [String] = []
        out_.append("Device RSSI offsets, reference \(reference), origin \(table.origin.rawValue)")
        if table.origin != .measured {
            out_.append("  origin \(table.origin.rawValue): generated or public data, not a measurement of any phone")
        }
        out_.append("Entries:")
        for entry in table.entries.sorted(by: { ($0.receiver, $0.source.rawValue) < ($1.receiver, $1.source.rawValue) }) {
            out_.append(line(entry))
        }
        if !result.rejections.isEmpty {
            out_.append("Rejections:")
            for rejection in result.rejections {
                out_.append("  rejected \(rejection.receiver) \(rejection.source.rawValue): \(rejection.reason.rawValue)")
            }
        }
        let skipped = result.skipped
        out_.append("Samples skipped: \(skipped.invalidRSSI) invalid RSSI, \(skipped.noTruth) without truth position, "
            + "\(skipped.sparseKeys) cells with fewer than 3 samples")
        out_.append("Note: the standard error assumes independent cells and is optimistic (neighbouring cells share the shadowing field).")

        guard result.producedEntries > 0 else {
            out_.append("No entry could be produced; nothing written.")
            return (3, out_.joined(separator: "\n") + "\n")
        }
        do {
            try write(table, to: out)
        } catch {
            return fail("\(out): not writable (\(error))")
        }
        out_.append("Written: \(out)")
        return (0, out_.joined(separator: "\n") + "\n")
    }

    // MARK: check

    private static func check(_ arguments: [String]) -> (exitCode: Int32, stdout: String) {
        let (parsedOrNil, problem) = parse(arguments, options: [])
        if let problem { return fail(problem) }
        guard let parsed = parsedOrNil, parsed.positional.count == 1 else { return fail("check needs exactly one table file") }
        let (table, message) = read(parsed.positional[0])
        guard let table else { return fail(message ?? "invalid table") }
        var out: [String] = ["Valid table: origin \(table.origin.rawValue), reference \(table.reference), \(table.entries.count) entries"]
        if let notes = table.notes { out.append("  notes: \(notes)") }
        if table.origin != .measured {
            out.append("  origin \(table.origin.rawValue): not a measurement; the app accepts only origin measured")
        }
        for entry in table.entries.sorted(by: { ($0.receiver, $0.source.rawValue) < ($1.receiver, $1.source.rawValue) }) {
            out.append(line(entry))
        }
        return (0, out.joined(separator: "\n") + "\n")
    }

    // MARK: rebase

    private static func rebase(_ arguments: [String]) -> (exitCode: Int32, stdout: String) {
        let (parsedOrNil, problem) = parse(arguments, options: ["--to", "--out"])
        if let problem { return fail(problem) }
        guard let parsed = parsedOrNil else { return fail("invalid arguments") }
        guard let target = parsed.options["--to"] else { return fail("rebase needs --to <receiver>") }
        guard let out = parsed.options["--out"] else { return fail("rebase needs --out <table.json>") }
        guard parsed.positional.count == 1 else { return fail("rebase needs exactly one table file") }
        let (table, message) = read(parsed.positional[0])
        guard let table else { return fail(message ?? "invalid table") }
        do {
            let moved = try table.rebased(to: target)
            try write(moved, to: out)
            return (0, "Rebased from reference \(table.reference) to \(target), origin \(moved.origin.rawValue)\nWritten: \(out)\n")
        } catch {
            return fail("\(error)")
        }
    }
}
