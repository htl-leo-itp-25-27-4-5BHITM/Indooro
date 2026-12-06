import Foundation

/// All German instruction wording in one place (design D5). Informal "du" as in the rest of the app.
/// Provisional wording, not reviewed by a German speaker and not tested with customers.
public enum GuidanceText {
    /// Whole metres, rounded half away from zero, at least 1: "1 Meter", "12 Meter".
    public static func distance(_ meters: Float) -> String {
        // Clamp before converting: Int(Float) traps for values beyond the Int range.
        let value = meters.isFinite ? Int(min(max(1, meters.rounded(.toNearestOrAwayFromZero)), 1_000_000_000)) : 1
        return "\(value) Meter"
    }

    /// Verb phrase after the distance: "links abbiegen", "leicht rechts halten", "wenden".
    static func phrase(_ maneuver: GuidanceManeuver) -> String {
        switch maneuver {
        case .uTurn: return "wenden"
        case .arrive: return ""
        case let .turn(side, sharpness):
            let word = side == .left ? "links" : "rechts"
            switch sharpness {
            case .slight: return "leicht \(word) halten"
            case .normal: return "\(word) abbiegen"
            case .sharp: return "scharf \(word) abbiegen"
            }
        }
    }

    public static func turnText(
        _ maneuver: GuidanceManeuver, distanceMeters: Float, approximate: Bool, config: GuidanceConfig = .default
    ) -> String {
        let base = distanceMeters >= config.nowMeters
            ? "In \(distance(distanceMeters)) \(phrase(maneuver))"
            : "Jetzt \(phrase(maneuver))"
        guard approximate else { return base }
        return "Ungefähr " + base.prefix(1).lowercased() + base.dropFirst()
    }

    public static func arrivalText(title: String?, distanceMeters: Float, config: GuidanceConfig = .default) -> String {
        let trimmed = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (trimmed?.isEmpty ?? true) ? nil : trimmed
        if distanceMeters >= config.nowMeters {
            return "In \(distance(distanceMeters)): \(name ?? "Ziel")"
        }
        return name.map { "Ziel erreicht: \($0)" } ?? "Ziel erreicht"
    }

    public static func detailText(areaName: String) -> String {
        "Entlang \u{201E}\(areaName)\u{201C}"
    }

    /// "Danach rechts abbiegen" (without final period).
    public static func followUpText(_ maneuver: GuidanceManeuver) -> String {
        "Danach \(phrase(maneuver))"
    }

    /// Parts joined by ". " with exactly one final period.
    public static func accessibilityLabel(text: String, detail: String?, followUp: String?) -> String {
        let parts = [text, detail, followUp].compactMap { $0 }
        return parts.joined(separator: ". ") + "."
    }
}
