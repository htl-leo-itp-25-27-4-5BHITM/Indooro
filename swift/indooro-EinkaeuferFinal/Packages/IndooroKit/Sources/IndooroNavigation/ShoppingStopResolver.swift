import Foundation
import IndooroModels
#if canImport(simd)
import simd
#endif

// Moved from the app target (ShoppingListManager.swift) so that route resolution is tested on Linux
// (add-shopper-list-refresh-by-ids). Behaviour unchanged except for unavailable items.

struct ResolvedShoppingShelf {
    let id: Int64
    let title: String
    let mapPoint: CGPoint
}

/// Aufgeloeste Liste: Stopps (ungeordnet, in Listenreihenfolge), unaufloesbare und erledigte Artikel.
public struct ResolvedShoppingList {
    public let listID: UUID
    public let listName: String
    public let stops: [ShoppingStop]
    public let unresolvedItems: [ShoppingListItem]
    public let completedItems: [ShoppingListItem]
    public let totalStopCount: Int
    public let totalProductCount: Int
    /// Offene Artikel, deren Produkt nicht verfuegbar ist (kein Stopp, nicht in den Zaehlern).
    public var unavailableItems: [ShoppingListItem] = []

    public init(listID: UUID, listName: String, stops: [ShoppingStop], unresolvedItems: [ShoppingListItem], completedItems: [ShoppingListItem], totalStopCount: Int, totalProductCount: Int, unavailableItems: [ShoppingListItem] = []) {
        self.listID = listID
        self.listName = listName
        self.stops = stops
        self.unresolvedItems = unresolvedItems
        self.completedItems = completedItems
        self.totalStopCount = totalStopCount
        self.totalProductCount = totalProductCount
        self.unavailableItems = unavailableItems
    }
}

extension ShoppingRouteMode {
    public var planningMode: TourPlanningMode {
        self == .optimized ? .optimized : .listOrder
    }
}

extension ShoppingStop {
    public var planStop: TourPlanStop {
        TourPlanStop(
            id: id,
            title: title,
            mapPoint: SIMD2<Float>(Float(mapPoint.x), Float(mapPoint.y)),
            orderSeed: orderSeed,
            routeTarget: routeTarget.map { SIMD2<Float>(Float($0.x), Float($0.y)) }
        )
    }
}

public enum ShoppingStopResolver {
    /// Loest die offenen Artikel zu Stopps auf, ohne zu ordnen oder zu planen.
    /// `accessCells`: Zugangszellen der Regale (`ShelfAccessCells`); ein Regal mit Zugangszelle bekommt sie als Routenziel,
    /// der Regalmittelpunkt bleibt der Kartenpunkt. Ohne Angabe zielt die Route wie bisher auf den Mittelpunkt.
    /// `storeCode`: store of `layoutElements`; items of another store have no place there (`seen(inStore:)`).
    public static func resolve(for list: ShoppingList, layoutElements: [LayoutElement], accessCells: ShelfAccessCells? = nil, storeCode: String? = nil) -> ResolvedShoppingList {
        var list = list
        list.items = list.items.map { $0.seen(inStore: storeCode) }
        let completedItems = list.items
            .filter { $0.status.isCompleted }
            .sorted { $0.updatedAt > $1.updatedAt }

        let allOpenItems = list.items
            .filter { $0.status == .open }
            .sorted(by: ShoppingListItem.sortByListOrder)
        // add-shopper-list-refresh-by-ids: nicht verfuegbare Artikel werden weder Stopp noch "unaufgeloest".
        let (openItems, unavailableItems) = ShoppingItemRouting.partition(openItems: allOpenItems)

        var grouped: [String: (shelf: ResolvedShoppingShelf, items: [ShoppingListItem])] = [:]
        var unresolvedItems: [ShoppingListItem] = []

        for item in openItems {
            guard let layoutCode = item.layoutCode,
                  let shelf = resolveShelf(for: layoutCode, elements: layoutElements) else {
                unresolvedItems.append(item)
                continue
            }

            let key = "shelf-\(shelf.id)"
            if grouped[key] == nil {
                grouped[key] = (shelf, [])
            }
            grouped[key]?.items.append(item)
        }

        let stops = grouped.values.map { bucket in
            ShoppingStop(
                id: "shelf-\(bucket.shelf.id)",
                shelfID: bucket.shelf.id,
                title: bucket.shelf.title,
                mapPoint: bucket.shelf.mapPoint,
                items: bucket.items.sorted(by: ShoppingListItem.sortByListOrder),
                orderSeed: bucket.items.map(\.effectiveSortOrder).min() ?? 0,
                routeTarget: accessCells?.accessPoint(forElementID: bucket.shelf.id).map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) }
            )
        }

        let totalStopCount = Set<Int64>(
            list.items.compactMap { item in
                guard item.status != .open || item.availability != .unavailable,
                      let layoutCode = item.layoutCode else {
                    return nil
                }
                return resolveShelf(for: layoutCode, elements: layoutElements)?.id
            }
        ).count

        return ResolvedShoppingList(
            listID: list.id,
            listName: list.name,
            stops: listOrdered(stops),
            unresolvedItems: unresolvedItems,
            completedItems: completedItems,
            totalStopCount: totalStopCount,
            totalProductCount: list.items
                .filter { $0.status != .open || $0.availability != .unavailable }
                .reduce(0) { $0 + $1.quantity },
            unavailableItems: unavailableItems
        )
    }

    /// Stopps in Listenreihenfolge (orderSeed, Titel).
    public static func listOrdered(_ stops: [ShoppingStop]) -> [ShoppingStop] {
        let byID = Dictionary(stops.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return TourPlanner.listOrder(stops.map(\.planStop)).compactMap { byID[$0.id] }
    }

    /// Planungsstart: projizierte Position, sonst Mitte des Eingangs, sonst `nil` (Listenreihenfolge).
    public static func planningStart(position: CGPoint?, layoutElements: [LayoutElement]) -> SIMD2<Float>? {
        if let position {
            return SIMD2<Float>(Float(position.x), Float(position.y))
        }
        return entrancePoint(in: layoutElements)
    }

    public static func entrancePoint(in layoutElements: [LayoutElement]) -> SIMD2<Float>? {
        guard let entrance = layoutElements.first(where: { $0.type == "entrance" }) else {
            return nil
        }
        return SIMD2<Float>(
            Float(entrance.x + (entrance.width ?? 1) / 2),
            Float(entrance.y + (entrance.height ?? 1) / 2)
        )
    }

    /// Ordnet Stopps mit dem `TourPlanner` (nur bei Planungsereignissen aufrufen).
    public static func orderedStops(
        _ stops: [ShoppingStop],
        start: SIMD2<Float>?,
        graph: IndoorGraph?,
        mode: ShoppingRouteMode
    ) -> [ShoppingStop] {
        let byID = Dictionary(stops.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = TourPlanner.order(
            stops: stops.map(\.planStop),
            start: start,
            graph: graph,
            mode: mode.planningMode
        )
        return ordered.compactMap { byID[$0.id] }
    }

    public static func makeSnapshot(
        from resolved: ResolvedShoppingList,
        routeMode: ShoppingRouteMode,
        orderedStops: [ShoppingStop]
    ) -> ShoppingRouteSnapshot {
        ShoppingRouteSnapshot(
            listID: resolved.listID,
            listName: resolved.listName,
            routeMode: routeMode,
            orderedStops: orderedStops,
            unresolvedItems: resolved.unresolvedItems,
            completedItems: resolved.completedItems,
            totalStopCount: resolved.totalStopCount,
            totalProductCount: resolved.totalProductCount,
            unavailableItems: resolved.unavailableItems
        )
    }

    /// Vorschau fuer Listen ohne Tour: plant einmal ab Start (projizierte Position, sonst Eingang).
    public static func makeSnapshot(
        for list: ShoppingList,
        routeMode: ShoppingRouteMode,
        userPosition: CGPoint?,
        graph: IndoorGraph?,
        layoutElements: [LayoutElement],
        storeCode: String? = nil
    ) -> ShoppingRouteSnapshot {
        let resolved = resolve(for: list, layoutElements: layoutElements, storeCode: storeCode)
        let ordered = orderedStops(
            resolved.stops,
            start: planningStart(position: userPosition, layoutElements: layoutElements),
            graph: graph,
            mode: routeMode
        )
        return makeSnapshot(from: resolved, routeMode: routeMode, orderedStops: ordered)
    }

    private static func resolveShelf(
        for layoutCode: String,
        elements: [LayoutElement]
    ) -> ResolvedShoppingShelf? {
        let shelf = elements.first { $0.type != "beacon" && $0.matchesProductLayoutCode(layoutCode) }

        guard let shelf else {
            return nil
        }

        let titleBase = shelf.label?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title: String
        if let titleBase, !titleBase.isEmpty {
            title = titleBase
        } else if let categoryCode = shelf.resolvedCategoryCode {
            title = "Regal \(categoryCode)"
        } else if let category = shelf.categoryBase {
            title = "Regal \(category)"
        } else {
            title = "Regal"
        }

        return ResolvedShoppingShelf(
            id: shelf.id,
            title: title,
            mapPoint: CGPoint(
                x: shelf.x + (shelf.width ?? 1) / 2,
                y: shelf.y + (shelf.height ?? 1) / 2
            )
        )
    }
}
