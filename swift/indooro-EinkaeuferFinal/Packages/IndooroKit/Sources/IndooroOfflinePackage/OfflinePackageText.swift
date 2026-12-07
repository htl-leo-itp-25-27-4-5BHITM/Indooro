import Foundation

/// All German strings of the offline package in one place (UI text, VoiceOver reads the same).
public enum OfflinePackageText {
    public static let packagePrefix = "Offline-Paket vom "
    public static let standUnknown = "Offline-Paket, Stand unbekannt"
    public static let catalogueIncomplete = "Katalog unvollständig: mehr als 10 000 Produkte."
    public static let searchFeedback = "Offline-Suche: Ergebnisse können von der Online-Suche abweichen."

    public static func withoutPrice(count: Int) -> String {
        count == 1 ? "1 Produkt ohne Preis wird offline nicht angezeigt."
                   : "\(count) Produkte ohne Preis werden offline nicht angezeigt."
    }
}
