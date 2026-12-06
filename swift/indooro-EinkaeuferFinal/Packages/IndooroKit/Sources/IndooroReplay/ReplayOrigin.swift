import Foundation

/// Provenance of a recording as the replay reports it. Only an explicit declaration in the session line counts.
///
/// Rules (the same as `RecordingOrigin.resolve` of `extend-recording-format-provenance`): a session line of schema
/// `indooro-recording/3` or later with `origin` one of `measured`, `simulated`, `external` gives that value. A
/// recording of schema `/2`, one without a session line (format 1) or without an explicit origin resolves to
/// `unknown`. The file name never has an effect. Only an explicit `measured` qualifies as measured evidence.
public enum ReplayOrigin: String, Sendable, CaseIterable {
    case measured, simulated, external, unknown

    /// Reads the first `session` line of the raw recording text (the base Swift model does not expose `origin`).
    public static func resolve(recordingJSONL: String) -> ReplayOrigin {
        guard let session = sessionObject(recordingJSONL: recordingJSONL),
              let schema = session["schema"] as? String,
              schema != "indooro-recording/2", schema != "indooro-recording/1",
              let raw = session["origin"] as? String,
              let origin = ReplayOrigin(rawValue: raw), origin != .unknown else {
            return .unknown
        }
        return origin
    }

    /// The raw JSON object of the first session line, if any.
    static func sessionObject(recordingJSONL: String) -> [String: Any]? {
        for line in recordingJSONL.split(whereSeparator: \.isNewline) {
            guard line.contains("\"session\"") else { continue }
            guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  object["type"] as? String == "session" else { continue }
            return object
        }
        return nil
    }

    /// Generated or public data: labelled SYNTHETIC, never a measurement.
    public var isSynthetic: Bool { self == .simulated || self == .external }
}
