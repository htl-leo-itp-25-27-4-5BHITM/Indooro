import Foundation
import IndooroReplay

// indooro-device-offsets: fits, checks and rebases per-receiver RSSI offset tables (indooro-device-rssi-offsets/1).
// Offline only. Builds on macOS and Linux. The logic lives in `DeviceOffsetsCommand` (IndooroReplay).
// Exit codes: 0 done, 2 invalid input or arguments, 3 fit produced no entry.

let outcome = DeviceOffsetsCommand.run(arguments: Array(CommandLine.arguments.dropFirst()))
if outcome.exitCode == 2 {
    FileHandle.standardError.write(Data(outcome.stdout.utf8))
} else {
    print(outcome.stdout, terminator: "")
}
exit(outcome.exitCode)
