import Foundation
import IndooroNavigation
import IndooroReplay

// indooro-replay: replays one indooro-recording through any number of positioning strategies and prints a summary.
// Offline only: no network, no app, no feature flag. Builds on macOS and Linux.
// Usage: see `swift/indooro-EinkaeuferFinal/TESTING.md` and `scripts/field/compare_positioning.sh`.
//
// Exit codes: 0 done, 2 wrong call, unreadable input or unknown strategy,
// 3 no epoch with truth (nothing to evaluate; files are still written).

let knownIDs = PositioningStrategyRegistry.availableIDs.map(\.rawValue).joined(separator: ", ")
let usage = """
Usage: indooro-replay <recording.jsonl> --layout <layout.json> [--strategies <id,id,...>] [--out <dir>] [--name <name>] [--warmup <seconds>]
                      [--device-offsets <table.json>]
       indooro-replay --version

  <recording.jsonl>  recording in format indooro-recording/1, /2 or /3 (anonymised copy recommended)
  --layout           layout JSON (LayoutData, or the answer of layout/current)
  --strategies       comma separated strategy ids (alias --strategy), default: trilateration; known: \(knownIDs)
  --out              directory for <name>-comparison.csv/.json/.txt and <name>-<strategy>-ticks.csv;
                     without --out only the summary is printed and nothing is written
  --name             output name, default: file name without extension
  --warmup           warm-up in seconds for all strategies, default: app default (1.2)
  --device-offsets   per-receiver RSSI offsets (indooro-device-rssi-offsets/1, see `indooro-device-offsets`); the receiver is
                     the session's receiver, else deviceModel. Without the option nothing is corrected. The output states
                     reference, origin and the applied offset.
  --version          print one line `indooro-replay build tree=<git tree of IndooroKit|unstamped> commit=... dirty=... swift=... platform=...`
                     and exit 0; ignores every other argument

Exit codes: 0 done, 2 wrong call / unreadable input / unknown strategy, 3 no epoch with truth (files are still written)
"""

func fail(_ message: String, code: Int32 = 2) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(code)
}

var arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--version") {
    print(BuildStamp.versionLine)
    exit(0)
}
if arguments.isEmpty || arguments.contains("--help") || arguments.contains("-h") {
    print(usage)
    exit(arguments.isEmpty ? 2 : 0)
}

var recordingPath: String?
var layoutPath: String?
var outDirectory: String?
var name: String?
var warmup: Double?
var strategyOption: String?
var deviceOffsetsPath: String?

while !arguments.isEmpty {
    let argument = arguments.removeFirst()
    func value() -> String {
        guard !arguments.isEmpty else { fail("Missing value for \(argument)\n\n\(usage)") }
        return arguments.removeFirst()
    }
    switch argument {
    case "--layout": layoutPath = value()
    case "--out": outDirectory = value()
    case "--name": name = value()
    case "--strategies", "--strategy": strategyOption = value()
    case "--device-offsets": deviceOffsetsPath = value()
    case "--warmup":
        guard let seconds = Double(value()), seconds >= 0 else { fail("--warmup needs a number of seconds >= 0") }
        warmup = seconds
    default:
        guard !argument.hasPrefix("-") else { fail("Unknown option \(argument)\n\n\(usage)") }
        guard recordingPath == nil else { fail("Only one recording per call\n\n\(usage)") }
        recordingPath = argument
    }
}

guard let recordingPath else { fail("No recording given\n\n\(usage)") }
guard let layoutPath else { fail("No --layout given\n\n\(usage)") }

// The command line decides alone: option, else the default. The environment variable of the app (DEBUG builds)
// does not apply here (spec "The strategy is selected by configuration"), so a replay never changes with the shell.
let strategyList = strategyOption.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
    ?? PositioningStrategyID.trilateration.rawValue
let strategies = strategyList
    .split(separator: ",")
    .map { PositioningStrategyID(rawValue: $0.trimmingCharacters(in: .whitespaces)) }
    .filter { !$0.rawValue.isEmpty }
if strategies.isEmpty { fail("No strategy given\n\n\(usage)") }
for id in strategies where !PositioningStrategyRegistry.availableIDs.contains(id) {
    fail("Unknown strategy \(id.rawValue). Known strategies: \(knownIDs)")
}

let recordingURL = URL(fileURLWithPath: recordingPath)
let recordingText: String
let layoutData: Data
do {
    recordingText = try String(contentsOf: recordingURL, encoding: .utf8)
    layoutData = try Data(contentsOf: URL(fileURLWithPath: layoutPath))
} catch {
    fail("Input not readable: \(error.localizedDescription)")
}

var deviceOffsets: DeviceRSSIOffsetTable?
if let deviceOffsetsPath {
    do {
        deviceOffsets = try DeviceRSSIOffsetTable.decode(Data(contentsOf: URL(fileURLWithPath: deviceOffsetsPath)))
    } catch {
        fail("--device-offsets: \(error)")
    }
}

let baseName = name ?? recordingURL.deletingPathExtension().lastPathComponent
let result: ReplayComparisonResult
do {
    result = try ReplayComparison.run(
        recordingJSONL: recordingText,
        layoutJSON: layoutData,
        recordingName: recordingURL.lastPathComponent,
        strategies: strategies,
        options: ReplayComparisonOptions(warmupSeconds: warmup, deviceOffsets: deviceOffsets)
    )
} catch {
    fail("\(error)")
}

let summary = result.summaryText()
print(summary, terminator: "")

if let outDirectory {
    let directory = URL(fileURLWithPath: outDirectory, isDirectory: true)
    do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func write(_ text: String, _ file: String) throws {
            try text.write(to: directory.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }
        var written = ["\(baseName)-comparison.csv", "\(baseName)-comparison.json", "\(baseName)-comparison.txt"]
        try write(result.csv(), written[0])
        try result.json().write(to: directory.appendingPathComponent(written[1]), options: .atomic)
        try write(summary, written[2])
        for info in result.strategies {
            let file = "\(baseName)-\(info.id.rawValue)-ticks.csv"
            try write(result.tickCSV(info.id), file)
            written.append(file)
        }
        print("\nWritten to \(directory.path): \(written.joined(separator: ", "))")
    } catch {
        fail("Output not writable: \(error.localizedDescription)")
    }
}

exit(result.hasEvaluableEpochs ? 0 : 3)
