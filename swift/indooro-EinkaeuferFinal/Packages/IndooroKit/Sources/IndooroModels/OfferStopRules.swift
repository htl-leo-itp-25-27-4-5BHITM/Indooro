import Foundation

public enum NotOfferedReason: Hashable, Sendable {
    /// The retailer did not allow a stop, or the server found no place: information only.
    case noRouteStop
    /// The loaded layout has no matching shelf element (older or different layout than the server's).
    case placeNotInLayout
}

public enum StopDecision: Hashable, Sendable {
    case offered
    case notOffered(NotOfferedReason)
    case alreadyAdded
    case limitReached
}

public enum OfferStopRules {
    // provisional: open question 1 of the design
    public static let maxOpenOfferItems = 5

    /// Pure and deterministic. The app never adds an offer item without the shopper's action.
    public static func canBeStop(_ offer: StoreOffer, shelves: [LayoutElement], list: ShoppingList) -> StopDecision {
        guard offer.routeStop, let placement = offer.placement else {
            return .notOffered(.noRouteStop)
        }
        let resolvable = shelves.contains {
            String($0.id) == placement.shelfElementId && $0.matchesProductLayoutCode(placement.layoutCode)
        }
        guard resolvable else { return .notOffered(.placeNotInLayout) }

        let openOfferItems = list.items.filter { $0.status == .open && $0.offerID != nil }
        if openOfferItems.contains(where: { $0.offerID == offer.id }) { return .alreadyAdded }
        if openOfferItems.count >= maxOpenOfferItems { return .limitReached }
        return .offered
    }
}

/// German texts of the offer feature in one place.
public enum OfferTexts {
    public static let sectionTitle = "Aktionen in diesem Markt"
    public static let addButton = "Als Stopp hinzufügen"
    public static let ended = "Aktion beendet"

    public static func itemLine(label: String) -> String { "Aktion: \(label)" }
    public static func placeText(shelfTitle: String) -> String { "Aktionsplatz: \(shelfTitle)" }
    public static func untilText(_ validTo: String) -> String { "bis \(germanDate(validTo))" }
    public static func addButtonAccessibilityLabel(productName: String) -> String {
        "\(productName) als Stopp zur Liste hinzufügen"
    }

    public static func caption(for decision: StopDecision) -> String? {
        switch decision {
        case .offered: return nil
        case .notOffered(.noRouteStop): return "Nur zur Information"
        case .notOffered(.placeNotInLayout): return "Platz in der Karte nicht gefunden"
        case .alreadyAdded: return "Schon in der Liste"
        case .limitReached: return "Höchstens \(OfferStopRules.maxOpenOfferItems) Aktions-Stopps pro Liste"
        }
    }

    /// `2026-12-12` -> `12.12.2026`; other text is returned unchanged.
    public static func germanDate(_ isoDay: String) -> String {
        guard OfferValidity.isRealCalendarDay(isoDay) else { return isoDay }
        let p = isoDay.split(separator: "-")
        return "\(p[2]).\(p[1]).\(p[0])"
    }

    /// `1.79` -> `1,79` (independent of the device locale).
    public static func priceForSpeech(_ price: Double) -> String {
        String(format: "%.2f", price).replacingOccurrences(of: ".", with: ",")
    }

    /// One accessibility element per card; the state caption is appended by the view.
    public static func accessibilityLabel(for offer: StoreOffer) -> String {
        "\(offer.label), \(offer.productName), Aktionspreis \(priceForSpeech(offer.offerPrice)) Euro, gültig bis \(germanDate(offer.validTo))"
    }
}
