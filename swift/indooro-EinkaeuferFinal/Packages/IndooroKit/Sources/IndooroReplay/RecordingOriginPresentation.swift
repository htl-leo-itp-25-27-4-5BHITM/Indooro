import Foundation
import IndooroNavigation

/// Presentation of `RecordingOrigin` in the replay output. Resolution is `RecordingOrigin.resolve` (one resolver,
/// shared table `recording/schema/origin-resolution.json`); nothing here decides an origin.
extension RecordingOrigin {
    /// Generated or public data: labelled SYNTHETIC, never a measurement.
    var isSynthetic: Bool { self == .simulated || self == .external }

    /// Same wording as `LABELS` in `scripts/field/recording_origin.py`, so that reports and replay text agree.
    var label: String {
        switch self {
        case .measured: return "gemessen (origin measured)"
        case .simulated: return "SIMULIERT (keine Messung)"
        case .external: return "EXTERN (Fremddaten, keine eigene Messung)"
        case .unknown: return "UNBEKANNT (kein Messnachweis)"
        }
    }
}

/// The first `session` line of the raw recording text as JSON object (all fields as written), `nil` without one.
func rawSessionObject(recordingJSONL: String) -> [String: Any]? {
    for line in recordingJSONL.split(whereSeparator: \.isNewline) {
        guard line.contains("\"session\"") else { continue }
        guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
              object["type"] as? String == "session" else { continue }
        return object
    }
    return nil
}
