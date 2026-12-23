import Foundation

/// Pure logic of the list refresh (add-shopper-list-refresh-by-ids): which ids to ask for, how an answer of
/// `GET /products/by-ids` is applied to a list, and when a refresh is due. No I/O, no UI.
public enum ShoppingListRefresh {
    /// Backend limit of `GET /products/by-ids`.
    public static let batchSize = 100
    /// Minimum time between two refreshes of the same items.
    public static let minInterval: TimeInterval = 300

    public struct Result: Sendable {
        public let list: ShoppingList
        /// Items whose place or availability changed (not items that only got a new check date).
        public let changedItemIDs: [UUID]
        /// Product ids of open items that were not part of the answer.
        public let unknownProductIDs: [Int]
    }

    /// Product ids of open items with a `productID`, distinct and ascending.
    public static func productIDs(in list: ShoppingList) -> [Int] {
        Array(Set(list.items.filter { $0.status == .open }.compactMap(\.productID))).sorted()
    }

    public static func batches(_ ids: [Int], size: Int = batchSize) -> [[Int]] {
        guard size > 0, !ids.isEmpty else { return [] }
        return stride(from: 0, to: ids.count, by: size).map { Array(ids[$0..<min($0 + size, ids.count)]) }
    }

    /// Due when any requested item (open, with product id) was never checked or the oldest check is at least
    /// `minInterval` seconds old, or when one belongs to another store than `storeCode`. No requested item: not due.
    public static func isDue(
        items: [ShoppingListItem], now: Date, minInterval: TimeInterval = minInterval, storeCode: String? = nil
    ) -> Bool {
        let requested = items.filter { $0.status == .open && $0.productID != nil }
        guard !requested.isEmpty else { return false }
        if let storeCode, requested.contains(where: { $0.storeCode != nil && $0.storeCode != storeCode }) { return true }
        var oldest = Date.distantFuture
        for item in requested {
            guard let checked = item.availabilityCheckedAt else { return true }
            oldest = min(oldest, checked)
        }
        return now.timeIntervalSince(oldest) >= minInterval
    }

    /// Applies an answer to the list as it is now. Only items that are open at this moment and whose product is
    /// in the answer change; the first occurrence of a repeated id wins; a blank answered place keeps the stored one
    /// of the same store. `storeCode` is the store that answered: answered items belong to it from now on.
    public static func apply(_ products: [Product], to list: ShoppingList, now: Date, storeCode: String? = nil) -> Result {
        var answers: [Int: Product] = [:]
        for product in products where answers[product.id] == nil {
            answers[product.id] = product
        }

        var updated = list
        var changed: [UUID] = []
        var unknown = Set<Int>()

        for index in updated.items.indices {
            let item = updated.items[index]
            guard item.status == .open, let productID = item.productID else { continue }
            guard let answer = answers[productID] else {
                unknown.insert(productID)
                continue
            }

            var next = item
            let answered = answer.layoutCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let isOtherStore = storeCode != nil && item.storeCode != nil && item.storeCode != storeCode
            let newCode: String? = answered.isEmpty && !isOtherStore ? item.layoutCode : answer.layoutCode

            switch answer.availability {
            case .relocated:
                if let old = item.layoutCode, old != newCode {
                    next.previousLayoutCode = old
                } else if item.availability != .relocated {
                    next.previousLayoutCode = nil
                }
                next.availability = .relocated
                next.availabilityReason = nil
            case .unavailable:
                next.previousLayoutCode = nil
                next.availability = .unavailable
                next.availabilityReason = answer.availabilityReason
            case .available, nil:
                next.previousLayoutCode = nil
                next.availability = nil
                next.availabilityReason = nil
            }
            next.layoutCode = newCode
            next.storeCode = storeCode ?? item.storeCode

            let didChange = next.layoutCode != item.layoutCode
                || next.availability != item.availability
                || next.availabilityReason != item.availabilityReason
                || next.previousLayoutCode != item.previousLayoutCode
                || isOtherStore
            next.availabilityCheckedAt = now
            if didChange {
                next.updatedAt = now
                changed.append(item.id)
            }
            updated.items[index] = next
        }

        if !changed.isEmpty {
            updated.updatedAt = now
        }
        return Result(list: updated, changedItemIDs: changed, unknownProductIDs: unknown.sorted())
    }
}

/// Single place that decides which open items can become route stops.
public enum ShoppingItemRouting {
    public static func partition(openItems: [ShoppingListItem]) -> (routable: [ShoppingListItem], unavailable: [ShoppingListItem]) {
        var routable: [ShoppingListItem] = []
        var unavailable: [ShoppingListItem] = []
        for item in openItems {
            if item.availability == .unavailable {
                unavailable.append(item)
            } else {
                routable.append(item)
            }
        }
        return (routable, unavailable)
    }
}

/// German customer texts for availability states. Never shows a layout code.
public enum ShoppingItemNotice {
    public static let relocatedText = "Verlegt – neuer Platz in der Karte"
    public static let outOfStockText = "Derzeit nicht verfügbar"
    public static let discontinuedText = "Nicht mehr im Sortiment"

    public static func text(for item: ShoppingListItem) -> String? {
        switch item.availability {
        case .relocated:
            return relocatedText
        case .unavailable:
            return item.availabilityReason == .discontinued ? discontinuedText : outOfStockText
        case .available, nil:
            return nil
        }
    }

    public static func accessibilityLabel(for item: ShoppingListItem) -> String? {
        switch item.availability {
        case .relocated:
            return "\(item.name), verlegt, neuer Platz in der Karte"
        case .unavailable:
            let reason = item.availabilityReason == .discontinued ? "nicht mehr im Sortiment" : "derzeit nicht verfügbar"
            return "\(item.name), \(reason)"
        case .available, nil:
            return nil
        }
    }
}

extension ShoppingItemNotice {
    /// Section title in list and tour view for open unavailable items.
    public static let unavailableSectionTitle = "Nicht verfügbar"
}

extension ShoppingList {
    /// Quantity of open items whose product is reported unavailable.
    public var unavailableItemCount: Int {
        items.filter { $0.status == .open && $0.availability == .unavailable }.reduce(0) { $0 + $1.quantity }
    }

    /// List row subtitle: "n offen, k erledigt"; with unavailable items "n offen, m nicht verfügbar, k erledigt"
    /// where n excludes the m unavailable ones.
    public var rowSubtitle: String {
        let unavailable = unavailableItemCount
        guard unavailable > 0 else { return "\(openItemCount) offen, \(completedItemCount) erledigt" }
        return "\(openItemCount - unavailable) offen, \(unavailable) nicht verfügbar, \(completedItemCount) erledigt"
    }
}
