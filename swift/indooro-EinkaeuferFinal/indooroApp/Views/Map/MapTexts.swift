import CoreGraphics
import IndooroModels
import IndooroNavigation

extension LayoutElement {
    /// The one place that splits a layout label like „Gang 1 – Obst & Gemüse“ into aisle and product area.
    /// Map labels, tour and target card use it. Labels without an aisle prefix are the area themselves.
    var areaAndAisle: (area: String, aisle: String?)? {
        guard let title = displayMapTitle else { return nil }
        let parts = title.components(separatedBy: " – ").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let head = parts.first, !head.isEmpty else { return nil }
        let isAisle = head.range(of: #"^(Gang|Regal|Reihe)\s+\S+$"#, options: .regularExpression) != nil
        guard isAisle, parts.count > 1 else { return (head, nil) }
        return (parts.dropFirst().joined(separator: " – "), head)
    }

    var productArea: String? { areaAndAisle?.area }
}

extension StoreFloor {
    /// Fixture that carries a product with this layout code.
    func shelf(forLayoutCode code: String?) -> LayoutElement? {
        guard let code, !code.isEmpty else { return nil }
        return elements.first { $0.matchesProductLayoutCode(code) }
    }

    /// Where a product stands, in the shopper's words: „Obst & Gemüse, Gang 1“, else „Regal 2“. `nil`: not on this floor.
    /// List, search, map search and target card all show this text.
    func location(ofLayoutCode code: String?) -> String? {
        guard let code, let shelf = shelf(forLayoutCode: code) else { return nil }
        if let (area, aisle) = shelf.areaAndAisle { return [area, aisle].compactMap(\.self).joined(separator: ", ") }
        return ShelfLocationDescriptor.make(layoutCode: code, shelf: shelf)?.primary
    }

    /// Product area of a tour stop; the planner's title where the fixture has none.
    func area(of stop: ShoppingStop) -> String {
        elements.first { $0.id == stop.shelfID }?.productArea ?? stop.title
    }
}

/// Distance to the goal, worded by where the route starts. A simulated position is named as such.
enum RouteDistanceText {
    static func make(meters: Double, origin: NavigationRouteOriginKind, isSimulated: Bool) -> String {
        let distance = meters < 1 ? String(localized: "unter 1 m") : String(localized: "ca. \(Int(meters.rounded())) m")
        if isSimulated { return String(localized: "\(distance) (simuliert)") }
        switch origin {
        case .position: return String(localized: "noch \(distance)")
        case .entrance: return String(localized: "ab Eingang \(distance)")
        case .lastStop(let title): return String(localized: "ab \(title) \(distance)")
        }
    }
}
