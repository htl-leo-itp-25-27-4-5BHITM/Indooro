import Foundation

/// "Offline-Paket vom 06.12.2026, 14:30" in a fixed pattern so the text is identical on Linux and iOS (design D9).
public enum OfflineStandText {
    public static func text(confirmedAt: Date?, timeZone: TimeZone) -> String {
        guard let date = confirmedAt else { return OfflinePackageText.standUnknown }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "dd.MM.yyyy, HH:mm"
        return OfflinePackageText.packagePrefix + formatter.string(from: date)
    }

    /// The age line, plus the incomplete-catalogue line when the catalogue part is truncated.
    public static func lines(confirmedAt: Date?, truncated: Bool, timeZone: TimeZone) -> [String] {
        var result = [text(confirmedAt: confirmedAt, timeZone: timeZone)]
        if truncated { result.append(OfflinePackageText.catalogueIncomplete) }
        return result
    }
}
