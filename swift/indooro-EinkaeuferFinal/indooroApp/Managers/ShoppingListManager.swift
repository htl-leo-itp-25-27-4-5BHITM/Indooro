import UIKit
import IndooroModels
import Foundation
import Combine
import CoreGraphics
#if canImport(simd)
import simd
#endif
import IndooroNavigation
import IndooroPersistence

private func normalizedShoppingNote(_ rawNote: String?) -> String? {
    guard let rawNote else {
        return nil
    }

    let trimmed = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

private func mergedShoppingNote(existing: String?, incoming: String?) -> String? {
    let existingNote = normalizedShoppingNote(existing)
    let incomingNote = normalizedShoppingNote(incoming)

    switch (existingNote, incomingNote) {
    case (nil, nil):
        return nil
    case let (existing?, nil):
        return existing
    case let (nil, incoming?):
        return incoming
    case let (existing?, incoming?):
        if existing.caseInsensitiveCompare(incoming) == .orderedSame {
            return existing
        }
        if existing.localizedCaseInsensitiveContains(incoming) {
            return existing
        }
        if incoming.localizedCaseInsensitiveContains(existing) {
            return incoming
        }
        return "\(existing)\n\(incoming)"
    }
}

private func mergedSourceText(existing: String?, incoming: String?) -> String? {
    let existingText = normalizedShoppingNote(existing)
    let incomingText = normalizedShoppingNote(incoming)

    switch (existingText, incomingText) {
    case (nil, nil):
        return nil
    case let (existing?, nil):
        return existing
    case let (nil, incoming?):
        return incoming
    case let (existing?, incoming?):
        if existing.localizedCaseInsensitiveContains(incoming) {
            return existing
        }
        if incoming.localizedCaseInsensitiveContains(existing) {
            return incoming
        }
        return "\(existing), \(incoming)"
    }
}

private func normalizedIngredientName(_ value: String) -> String {
    value
        .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        .trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
}

private func recipeIngredientNote(ingredient: RecipeIngredient, recipeName: String) -> String {
    let amount = [ingredient.quantityTextForList, ingredient.displayUnitForList]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: " ")
    let amountPrefix = amount.isEmpty ? "" : "\(amount) "
    return "Aus \(recipeName): \(amountPrefix)\(ingredient.cleanDisplayName)"
}

private func movedItems<T>(_ items: [T], fromOffsets: IndexSet, toOffset: Int) -> [T] {
    var reordered = items
    let movingItems = fromOffsets.map { reordered[$0] }
    let removedBeforeInsertion = fromOffsets.filter { $0 < toOffset }.count

    for offset in fromOffsets.sorted(by: >) {
        reordered.remove(at: offset)
    }

    let adjustedOffset = toOffset - removedBeforeInsertion
    let insertionIndex = min(max(0, adjustedOffset), reordered.count)
    reordered.insert(contentsOf: movingItems, at: insertionIndex)
    return reordered
}

final class ShoppingListManager: ObservableObject {
    nonisolated deinit {}

    @Published private(set) var lists: [ShoppingList] = []
    @Published private(set) var selectedListID: UUID?
    @Published private(set) var revision = 0

    /// Store code of the active store; stored with every product added here. Set by `AppModel`.
    var activeStoreCode: () -> String? = { nil }

    private let repository: ShoppingListRepository
    private var persistGeneration = 0
    private var lastSend: Task<Void, Never>?

    /// Der Startzustand wird synchron aus dem Repository uebernommen (`initialSnapshot`), damit der erste
    /// Frame dieselben Listen zeigt wie zuvor. Aenderungen gehen entprellt in die Datei `lists.json`.
    init(repository: ShoppingListRepository = ShoppingPersistence.shared) {
        self.repository = repository
        load()
        ensureDefaultListExists()
    }

    /// Schreibt ausstehende Aenderungen sofort (App geht in den Hintergrund, Tests). Wartet zuerst, bis alle
    /// bisherigen Aenderungen beim Repository angekommen sind.
    @MainActor
    func flush() async {
        await lastSend?.value
        await repository.flush()
    }

    var selectedList: ShoppingList? {
        if let selectedListID,
           let selected = lists.first(where: { $0.id == selectedListID }) {
            return selected
        }
        return lists.first
    }

    func list(with id: UUID?) -> ShoppingList? {
        guard let id else {
            return selectedList
        }
        return lists.first(where: { $0.id == id })
    }

    func isSelectedList(_ listID: UUID) -> Bool {
        selectedList?.id == listID
    }

    func openItem(for product: Product, in listID: UUID? = nil) -> ShoppingListItem? {
        list(with: listID)?.items.first { $0.productID == product.id && $0.status == .open }
    }

    func containsProduct(_ product: Product, in listID: UUID? = nil) -> Bool {
        openItem(for: product, in: listID) != nil
    }

    func createList(named rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        let list = ShoppingList(name: trimmed)
        lists.insert(list, at: 0)
        selectedListID = list.id
        persist()
    }

    func renameList(_ id: UUID, to rawName: String) {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        mutateList(id: id) { list in
            list.name = trimmed
            list.updatedAt = Date()
        }
    }

    func selectList(_ id: UUID) {
        guard lists.contains(where: { $0.id == id }) else {
            return
        }
        selectedListID = id
        persist()
    }

    func deleteList(_ id: UUID) {
        guard lists.count > 1 else {
            return
        }

        lists.removeAll { $0.id == id }
        if selectedListID == id {
            selectedListID = lists.first?.id
        }
        persist()
    }

    @discardableResult
    func addProduct(
        _ product: Product,
        to listID: UUID? = nil,
        addedFromUpsell: Bool = false
    ) -> ShoppingListItem? {
        let targetListID = resolvedTargetListID(preferred: listID)
        guard let targetListID else {
            return nil
        }

        var createdItem: ShoppingListItem?
        mutateList(id: targetListID) { list in
            if let existingIndex = reuseEntry(in: &list.items, where: { $0.productID == product.id }) {
                // The product just picked says where it is in this store.
                place(product, on: &list.items[existingIndex])
                list.items[existingIndex].updatedAt = Date()
                list.items[existingIndex].addedFromUpsell = list.items[existingIndex].addedFromUpsell || addedFromUpsell
                createdItem = list.items[existingIndex]
            } else {
                let item = ShoppingListItem(
                    product: product,
                    sortOrder: nextSortOrder(in: list.items),
                    addedFromUpsell: addedFromUpsell,
                    storeCode: activeStoreCode()
                )
                list.items.append(item)
                createdItem = item
            }
            list.updatedAt = Date()
        }

        return createdItem
    }

    @discardableResult
    func addRecipeIngredients(
        recipe: RecipeDetail,
        mapping: RecipeProductMappingResponse,
        includeFreeIngredients: Bool,
        selectedIngredientIDs: Set<UUID>? = nil,
        to listID: UUID? = nil
    ) -> [ShoppingListItem] {
        let targetListID = resolvedTargetListID(preferred: listID)
        guard let targetListID else {
            return []
        }

        let statusByIngredientID = Dictionary(
            uniqueKeysWithValues: mapping.ingredients.map { ($0.ingredientId, $0) }
        )
        var changedItems: [ShoppingListItem] = []

        mutateList(id: targetListID) { list in
            var nextOrder = nextSortOrder(in: list.items)

            for ingredient in recipe.ingredients.sorted(by: { $0.position < $1.position }) {
                if let selectedIngredientIDs,
                   !selectedIngredientIDs.contains(ingredient.id) {
                    continue
                }

                let mappingStatus = statusByIngredientID[ingredient.id]
                let sourceNote = recipeIngredientNote(
                    ingredient: ingredient,
                    recipeName: recipe.displayTitle
                )

                if let mappedProduct = mappingStatus?.product,
                   let product = mappedProduct.product {
                    if let existingIndex = reuseEntry(in: &list.items, where: { $0.productID == product.id }) {
                        place(product, on: &list.items[existingIndex])
                        list.items[existingIndex].note = mergedShoppingNote(
                            existing: list.items[existingIndex].note,
                            incoming: sourceNote
                        )
                        list.items[existingIndex].sourceRecipeId = list.items[existingIndex].sourceRecipeId ?? recipe.id
                        list.items[existingIndex].sourceRecipeName = mergedSourceText(
                            existing: list.items[existingIndex].sourceRecipeName,
                            incoming: recipe.displayTitle
                        )
                        list.items[existingIndex].ingredientName = list.items[existingIndex].ingredientName ?? ingredient.cleanLocalizedDisplayName
                        list.items[existingIndex].ingredientQuantity = list.items[existingIndex].ingredientQuantity ?? ingredient.quantityTextForList
                        list.items[existingIndex].ingredientUnit = list.items[existingIndex].ingredientUnit ?? ingredient.displayUnitForList
                        list.items[existingIndex].mappingConfidence = mappingStatus?.confidence
                        list.items[existingIndex].manuallyConfirmed = mappingStatus?.manuallyConfirmed
                        list.items[existingIndex].updatedAt = Date()
                        changedItems.append(list.items[existingIndex])
                    } else {
                        let item = ShoppingListItem(
                            product: product,
                            sortOrder: nextOrder,
                            sourceRecipeId: recipe.id,
                            sourceRecipeName: recipe.displayTitle,
                            ingredientName: ingredient.cleanLocalizedDisplayName,
                            ingredientQuantity: ingredient.quantityTextForList,
                            ingredientUnit: ingredient.displayUnitForList,
                            mappingConfidence: mappingStatus?.confidence,
                            manuallyConfirmed: mappingStatus?.manuallyConfirmed,
                            storeCode: activeStoreCode()
                        )
                        list.items.append(item)
                        changedItems.append(item)
                        nextOrder += 1
                    }
                    continue
                }

                guard includeFreeIngredients else {
                    continue
                }

                let normalizedName = normalizedIngredientName(ingredient.cleanLocalizedDisplayName)
                if let existingIndex = reuseEntry(in: &list.items, where: {
                    $0.productID == nil
                        && normalizedIngredientName($0.ingredientName ?? $0.name) == normalizedName
                        && $0.sourceRecipeId == recipe.id
                }) {
                    list.items[existingIndex].note = mergedShoppingNote(
                        existing: list.items[existingIndex].note,
                        incoming: sourceNote
                    )
                    list.items[existingIndex].updatedAt = Date()
                    changedItems.append(list.items[existingIndex])
                } else {
                    let item = ShoppingListItem(
                        freeIngredientName: ingredient.cleanLocalizedDisplayName,
                        sortOrder: nextOrder,
                        sourceRecipeId: recipe.id,
                        sourceRecipeName: recipe.displayTitle,
                        ingredientQuantity: ingredient.quantityTextForList,
                        ingredientUnit: ingredient.displayUnitForList
                    )
                    list.items.append(item)
                    changedItems.append(item)
                    nextOrder += 1
                }
            }

            if !changedItems.isEmpty {
                list.updatedAt = Date()
            }
        }

        return changedItems
    }

    /// Stores the answer of the refresh by product ids in one write.
    func applyRefresh(listID: UUID, products: [Product], now: Date, storeCode: String?) -> ShoppingListRefresh.Result? {
        guard let list = list(with: listID) else { return nil }
        let result = ShoppingListRefresh.apply(products, to: list, now: now, storeCode: storeCode)
        if result.list != list { mutateList(id: listID) { $0 = result.list } }
        return result
    }

    /// The entry a newly added thing belongs to: the open one gets one more, else a finished one is opened again
    /// with the newly added quantity, so nothing appears twice.
    private func reuseEntry(in items: inout [ShoppingListItem], where matches: (ShoppingListItem) -> Bool) -> Int? {
        if let index = items.firstIndex(where: { $0.status == .open && matches($0) }) {
            items[index].quantity += 1
            return index
        }
        guard let index = items.firstIndex(where: matches) else { return nil }
        items[index].status = .open
        items[index].quantity = 1
        return index
    }

    private func place(_ product: Product, on item: inout ShoppingListItem) {
        item.layoutCode = product.layoutCode
        item.storeCode = activeStoreCode()
        item.availability = product.availability
        item.availabilityReason = product.availabilityReason
        item.previousLayoutCode = nil
        item.availabilityCheckedAt = nil
    }

    func updateItemStatus(
        _ itemID: UUID,
        in listID: UUID,
        status: ShoppingListItemStatus
    ) {
        mutateList(id: listID) { list in
            guard let index = list.items.firstIndex(where: { $0.id == itemID }) else {
                return
            }
            list.items[index].status = status
            list.items[index].updatedAt = Date()
            list.updatedAt = Date()
        }
    }

    func updateItemQuantity(
        _ itemID: UUID,
        in listID: UUID,
        quantity rawQuantity: Int
    ) {
        if rawQuantity <= 0 {
            removeItem(itemID, from: listID)
            return
        }

        let quantity = max(1, rawQuantity)
        mutateList(id: listID) { list in
            guard let index = list.items.firstIndex(where: { $0.id == itemID }) else {
                return
            }
            guard list.items[index].quantity != quantity else {
                return
            }

            list.items[index].quantity = quantity
            list.items[index].updatedAt = Date()
            list.updatedAt = Date()
        }
    }

    func updateItemNote(
        _ itemID: UUID,
        in listID: UUID,
        note: String?
    ) {
        let normalizedNote = normalizedShoppingNote(note)

        mutateList(id: listID) { list in
            guard let index = list.items.firstIndex(where: { $0.id == itemID }) else {
                return
            }
            guard list.items[index].trimmedNote != normalizedNote else {
                return
            }

            list.items[index].note = normalizedNote
            list.items[index].updatedAt = Date()
            list.updatedAt = Date()
        }
    }

    func markItems(
        _ itemIDs: [UUID],
        in listID: UUID,
        status: ShoppingListItemStatus
    ) {
        guard !itemIDs.isEmpty else {
            return
        }

        mutateList(id: listID) { list in
            var didChange = false
            for index in list.items.indices where itemIDs.contains(list.items[index].id) {
                list.items[index].status = status
                list.items[index].updatedAt = Date()
                didChange = true
            }
            if didChange {
                list.updatedAt = Date()
            }
        }
    }

    func removeItem(_ itemID: UUID, from listID: UUID) {
        mutateList(id: listID) { list in
            let originalCount = list.items.count
            list.items.removeAll { $0.id == itemID }
            if list.items.count != originalCount {
                list.updatedAt = Date()
            }
        }
    }

    func clearCompletedItems(in listID: UUID) {
        mutateList(id: listID) { list in
            let originalCount = list.items.count
            list.items.removeAll { $0.status.isCompleted }
            if list.items.count != originalCount {
                list.updatedAt = Date()
            }
        }
    }

    func openItems(in listID: UUID) -> [ShoppingListItem] {
        guard let list = list(with: listID) else {
            return []
        }

        return list.items
            .filter { $0.status == .open }
            .sorted(by: ShoppingListItem.sortByListOrder)
    }

    func moveOpenItems(
        in listID: UUID,
        fromOffsets: IndexSet,
        toOffset: Int
    ) {
        guard !fromOffsets.isEmpty else {
            return
        }

        mutateList(id: listID) { list in
            let openItems = list.items
                .filter { $0.status == .open }
                .sorted(by: ShoppingListItem.sortByListOrder)
            guard !openItems.isEmpty else {
                return
            }

            let reorderedOpenItems = movedItems(
                openItems,
                fromOffsets: fromOffsets,
                toOffset: toOffset
            )
            applyOpenItemOrder(reorderedOpenItems, to: &list)
            list.updatedAt = Date()
        }
    }

    func moveOpenItem(
        _ itemID: UUID,
        in listID: UUID,
        by offset: Int
    ) {
        guard offset != 0 else {
            return
        }

        mutateList(id: listID) { list in
            var openItems = list.items
                .filter { $0.status == .open }
                .sorted(by: ShoppingListItem.sortByListOrder)

            guard let currentIndex = openItems.firstIndex(where: { $0.id == itemID }) else {
                return
            }

            let targetIndex = max(0, min(openItems.count - 1, currentIndex + offset))
            guard currentIndex != targetIndex else {
                return
            }

            let movingItem = openItems.remove(at: currentIndex)
            openItems.insert(movingItem, at: targetIndex)
            applyOpenItemOrder(openItems, to: &list)
            list.updatedAt = Date()
        }
    }

    func makeTransferPackage(
        for listID: UUID,
        itemIDs: Set<UUID>? = nil,
        kind: ShoppingTransferKind,
        senderDisplayName: String? = nil,
        note: String? = nil
    ) throws -> ShoppingTransferPackage {
        guard let list = list(with: listID) else {
            throw ShoppingTransferError.emptySelection
        }

        let items: [ShoppingListItem]
        if let itemIDs {
            items = list.items
                .filter { itemIDs.contains($0.id) }
                .sorted(by: ShoppingListItem.sortByListOrder)
        } else {
            items = list.items.sorted(by: ShoppingListItem.sortByListOrder)
        }

        let transferItems = items.compactMap { ShoppingTransferItem(item: $0) }

        return try ShoppingTransferService.makePackage(
            from: list,
            items: transferItems,
            kind: kind,
            senderDisplayName: senderDisplayName,
            note: note
        )
    }

    func makeTransferPackage(
        for listID: UUID,
        selections: [ShoppingShareSelection]? = nil,
        kind: ShoppingTransferKind,
        senderDisplayName: String? = nil,
        note: String? = nil
    ) throws -> ShoppingTransferPackage {
        guard let list = list(with: listID) else {
            throw ShoppingTransferError.emptySelection
        }

        guard let selections else {
            let transferItems = list.items
                .sorted(by: ShoppingListItem.sortByListOrder)
                .compactMap { ShoppingTransferItem(item: $0) }

            return try ShoppingTransferService.makePackage(
                from: list,
                items: transferItems,
                kind: kind,
                senderDisplayName: senderDisplayName,
                note: note
            )
        }

        let quantityByItemID = Dictionary(
            selections.map { ($0.itemID, max(1, $0.quantity)) },
            uniquingKeysWith: { _, rhs in rhs }
        )

        let transferItems = list.items
            .filter { quantityByItemID[$0.id] != nil }
            .sorted(by: ShoppingListItem.sortByListOrder)
            .compactMap { item -> ShoppingTransferItem? in
                guard let quantity = quantityByItemID[item.id] else {
                    return nil
                }
                return ShoppingTransferItem(item: item, quantity: quantity)
            }

        return try ShoppingTransferService.makePackage(
            from: list,
            items: transferItems,
            kind: kind,
            senderDisplayName: senderDisplayName,
            note: note
        )
    }

    @discardableResult
    func importPackageAsNewList(
        _ package: ShoppingTransferPackage,
        preferredName rawName: String? = nil
    ) -> UUID? {
        let baseName = (rawName ?? package.suggestedImportedListName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let listName = baseName.isEmpty ? "Importierte Einkaufsliste" : baseName

        var list = ShoppingList(name: listName)
        list.items = package.items.enumerated().map { offset, item in
            ShoppingListItem(transferItem: item, sortOrder: offset)
        }
        list.updatedAt = Date()

        lists.insert(list, at: 0)
        selectedListID = list.id
        persist()
        return list.id
    }

    func mergePackage(_ package: ShoppingTransferPackage, into listID: UUID) {
        guard lists.contains(where: { $0.id == listID }) else {
            return
        }

        selectedListID = listID
        mutateList(id: listID) { list in
            var nextImportedSortOrder = nextSortOrder(in: list.items)

            for transferItem in package.items {
                if transferItem.status == .open,
                   let existingIndex = list.items.firstIndex(where: {
                       $0.productID == transferItem.productID && $0.status == .open
                   }) {
                    list.items[existingIndex].quantity += transferItem.quantity
                    list.items[existingIndex].updatedAt = Date()
                    list.items[existingIndex].note = mergedShoppingNote(
                        existing: list.items[existingIndex].note,
                        incoming: transferItem.note
                    )
                } else {
                    list.items.append(
                        ShoppingListItem(
                            transferItem: transferItem,
                            sortOrder: nextImportedSortOrder
                        )
                    )
                    nextImportedSortOrder += 1
                }
            }

            list.updatedAt = Date()
        }
    }

    func removeSharedSelections(
        _ selections: [ShoppingShareSelection],
        from listID: UUID
    ) {
        guard !selections.isEmpty else {
            return
        }

        let quantityByItemID = Dictionary(
            selections.map { ($0.itemID, max(1, $0.quantity)) },
            uniquingKeysWith: { lhs, rhs in lhs + rhs }
        )

        mutateList(id: listID) { list in
            var didChange = false

            for index in list.items.indices.reversed() {
                let itemID = list.items[index].id
                guard let removedQuantity = quantityByItemID[itemID] else {
                    continue
                }

                didChange = true
                if list.items[index].quantity <= removedQuantity {
                    list.items.remove(at: index)
                } else {
                    list.items[index].quantity -= removedQuantity
                    list.items[index].updatedAt = Date()
                }
            }

            if didChange {
                list.updatedAt = Date()
            }
        }
    }

    func removeItems(_ itemIDs: Set<UUID>, from listID: UUID) {
        guard !itemIDs.isEmpty else {
            return
        }

        mutateList(id: listID) { list in
            let originalCount = list.items.count
            list.items.removeAll { itemIDs.contains($0.id) }
            if list.items.count != originalCount {
                list.updatedAt = Date()
            }
        }
    }

    private func resolvedTargetListID(preferred listID: UUID?) -> UUID? {
        if let listID, lists.contains(where: { $0.id == listID }) {
            return listID
        }
        if let selectedListID, lists.contains(where: { $0.id == selectedListID }) {
            return selectedListID
        }
        return lists.first?.id
    }

    private func nextSortOrder(in items: [ShoppingListItem]) -> Int {
        (items.map(\.effectiveSortOrder).max() ?? -1) + 1
    }

    private func applyOpenItemOrder(
        _ orderedOpenItems: [ShoppingListItem],
        to list: inout ShoppingList
    ) {
        let sortOrderByID = Dictionary(
            uniqueKeysWithValues: orderedOpenItems.enumerated().map { index, item in
                (item.id, index)
            }
        )

        for index in list.items.indices {
            guard let sortOrder = sortOrderByID[list.items[index].id] else {
                continue
            }

            list.items[index].sortOrder = sortOrder
            list.items[index].updatedAt = Date()
        }
    }

    private func mutateList(id: UUID, _ mutate: (inout ShoppingList) -> Void) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else {
            return
        }
        mutate(&lists[index])
        if selectedListID == nil {
            selectedListID = lists[index].id
        }
        persist()
    }

    private func ensureDefaultListExists() {
        if lists.isEmpty {
            let defaultList = ShoppingList(name: "Meine Einkaufsliste")
            lists = [defaultList]
            selectedListID = defaultList.id
            persist()
            return
        }

        if selectedListID == nil || lists.contains(where: { $0.id == selectedListID }) == false {
            selectedListID = lists.first?.id
            persist()
        }
    }

    private func load() {
        let snapshot = repository.initialSnapshot
        self.lists = snapshot.lists.filter { !$0.isArchived }
        self.selectedListID = snapshot.selectedListID
    }

    private func persist() {
        revision += 1
        persistGeneration += 1
        let repository = repository
        let lists = lists
        let selectedListID = selectedListID
        let generation = persistGeneration
        let previous = lastSend
        lastSend = Task {
            await previous?.value
            await repository.setLists(lists, selectedListID: selectedListID, generation: generation)
        }
    }
}

/// Ereignis, das einen neuen Plan an die Navigations-Session meldet (design.md D1). Positionsupdates
/// sind kein Ereignis.
enum ShoppingSyncEvent {
    case listChanged
    case routeModeToggled
    case replanRequested
    case layoutChanged
    /// „Rückgängig“: this stop is open again and becomes the active one.
    case stopReopened(id: String)
}

/// The stop a tour left last, so that „Rückgängig“ can bring it back.
struct LeftStop: Equatable {
    let id: String
    let title: String
    let itemIDs: [UUID]
}

/// „Stopp 2 von 5“.
struct TourProgress: Equatable {
    let stopNumber: Int
    let stopCount: Int
    var text: String { String(localized: "Stopp \(stopNumber) von \(stopCount)") }
}

/// Result of a tour, counted in list entries.
struct TourSummary: Equatable {
    /// Status done.
    let found: Int
    let notFound: Int
    let skipped: Int
    /// Still open, because no shelf of the active store carries them.
    let withoutShelf: Int
}

extension ShoppingRouteSnapshot {
    /// `nil` once no stop is left.
    var tourProgress: TourProgress? {
        currentStopNumber.map { TourProgress(stopNumber: $0, stopCount: totalStopCount) }
    }

    var isFinished: Bool { currentStop == nil }

    var tourSummary: TourSummary {
        let found = completedItems.count { $0.status == .done }
        let notFound = completedItems.count { $0.status == .missing }
        return TourSummary(
            found: found, notFound: notFound, skipped: completedItems.count - found - notFound,
            withoutShelf: unresolvedItems.count
        )
    }
}

extension ShoppingStop {
    var navigationStop: NavigationStop {
        NavigationStop(id: id, title: title, mapPoint: SIMD2<Float>(mapPoint))
    }
}

@MainActor
final class ShoppingSessionManager: ObservableObject {
    nonisolated deinit {}

    @Published private(set) var activeListID: UUID?
    @Published private(set) var routeMode: ShoppingRouteMode = .optimized
    @Published private(set) var snapshot: ShoppingRouteSnapshot?
    /// `nil`: nothing to undo. Expires here, so no view can show an expired „Rückgängig“ again.
    @Published private(set) var lastLeftStop: LeftStop? {
        didSet {
            undoExpiry?.cancel()
            // VoiceOver users need more than five seconds, so their offer stays until the next stop.
            guard lastLeftStop != nil, !UIAccessibility.isVoiceOverRunning else { return }
            undoExpiry = Task { [weak self, undoLifetime] in
                try? await Task.sleep(for: undoLifetime)
                if !Task.isCancelled { self?.lastLeftStop = nil }
            }
        }
    }
    var undoLifetime: Duration = .seconds(5)
    private var undoExpiry: Task<Void, Never>?
    @Published private(set) var revision = 0

    private let listManager: ShoppingListManager
    private let storeContext: StoreContext
    private let beaconManager: BeaconManager
    /// Owns plan, route and active stop; this class only decides when they are planned.
    private let navigationSession: NavigationSession
    private let repository: ShoppingListRepository
    private var persistGeneration = 0
    private var lastSend: Task<Void, Never>?
    private let defaults: UserDefaults
    /// Items finished before the running tour started; the tour neither shows nor counts them. Kept in the
    /// defaults under the list on tour, because the stored session type belongs to IndooroKit.
    private var earlierItemIDs: Set<UUID> = []
    private static let earlierItemsKey = "shoppingTour.earlierItemIDs"

    /// Aktive Tour-Liste und Routenmodus liegen mit den Listen in `lists.json` (vorher `UserDefaults`).
    init(
        listManager: ShoppingListManager,
        storeContext: StoreContext,
        beaconManager: BeaconManager,
        navigationSession: NavigationSession,
        repository: ShoppingListRepository = ShoppingPersistence.shared,
        defaults: UserDefaults = .standard
    ) {
        self.defaults = defaults
        self.listManager = listManager
        self.storeContext = storeContext
        self.beaconManager = beaconManager
        self.navigationSession = navigationSession
        self.repository = repository
        let snapshot = repository.initialSnapshot
        self.routeMode = snapshot.routeMode
        self.activeListID = snapshot.activeTourListID
        if let activeListID,
           let stored = defaults.dictionary(forKey: Self.earlierItemsKey)?[activeListID.uuidString] as? [String] {
            earlierItemIDs = Set(stored.compactMap(UUID.init))
        }
    }

    var isActive: Bool {
        activeListID != nil
    }

    func startSession(
        for listID: UUID
    ) {
        if listID != activeListID {
            lastLeftStop = nil
            activeListID = listID
            earlierItemIDs = Set(listManager.list(with: listID)?.items.filter(\.status.isCompleted).map(\.id) ?? [])
            persistEarlierItems()
        }
        persistState()
        sync()
    }

    func stopSession() {
        lastLeftStop = nil
        activeListID = nil
        earlierItemIDs = []
        persistEarlierItems()
        snapshot = nil
        navigationSession.stopTour()
        persistState()
        revision += 1
    }

    func toggleRouteMode(
    ) {
        routeMode = routeMode == .optimized ? .listOrder : .optimized
        persistState()
        sync(event: .routeModeToggled)
    }

    /// „Neu planen“: Reihenfolge der offenen Stopps ab der aktuellen Position, der aktive Stopp darf wechseln.
    func replan(
    ) {
        sync(event: .replanRequested)
    }

    /// Meldet ein Planungsereignis. Der Plan wird nur hier (und nie bei Positionsupdates) berechnet; der
    /// Snapshot entsteht immer aus dem in der Navigations-Session gespeicherten Plan.
    func sync(
        event: ShoppingSyncEvent = .listChanged
    ) {
        guard let activeListID,
              var list = listManager.list(with: activeListID) else {
            if snapshot != nil {
                snapshot = nil
                navigationSession.stopTour()
                revision += 1
            }
            return
        }

        let floor = storeContext.floor
        let accessCells = ShelfAccessCells(
            gridWidth: Int(floor.width),
            gridHeight: Int(floor.height),
            elements: floor.elements
        )
        // An earlier item that is open again belongs to the tour from now on.
        let reopened = list.items.filter { $0.status == .open && earlierItemIDs.contains($0.id) }
        if !reopened.isEmpty {
            earlierItemIDs.subtract(reopened.map(\.id))
            persistEarlierItems()
        }
        list.items.removeAll { earlierItemIDs.contains($0.id) }

        let resolved = ShoppingStopResolver.resolve(
            for: list, layoutElements: floor.elements, accessCells: accessCells, storeCode: storeContext.activeStoreCode
        )

        apply(event: event, resolved: resolved, list: list)
        snapshot = storedSnapshot(resolved: resolved)
        revision += 1
    }

    func previewSnapshot(
        for listID: UUID,
        mode: ShoppingRouteMode? = nil
    ) -> ShoppingRouteSnapshot? {
        guard let list = listManager.list(with: listID) else {
            return nil
        }

        return ShoppingStopResolver.makeSnapshot(
            for: list,
            routeMode: mode ?? routeMode,
            userPosition: beaconManager.userPosition,
            graph: storeContext.navigationGraph,
            layoutElements: storeContext.floor.elements,
            storeCode: storeContext.activeStoreCode
        )
    }

    func markCurrentStopDone(
    ) {
        advanceCurrentStop(
            status: .done
        )
    }

    func skipCurrentStop(
    ) {
        advanceCurrentStop(
            status: .skipped
        )
    }

    /// Erledigt/uebersprungen wirkt auf den gespeicherten aktiven Stopp. Die Session rueckt auf den
    /// naechsten Stopp des gespeicherten Plans vor; es wird nichts neu optimiert.
    func advanceCurrentStop(
        status: ShoppingListItemStatus
    ) {
        guard let activeListID,
              let currentStop = snapshot?.currentStop else {
            sync()
            return
        }

        if status == .skipped {
            navigationSession.stopSkipped()
        } else {
            navigationSession.stopCompleted()
        }
        lastLeftStop = LeftStop(id: currentStop.id, title: currentStop.title, itemIDs: currentStop.itemIDs)
        listManager.markItems(currentStop.itemIDs, in: activeListID, status: status)
        // Die Stoppmenge entspricht jetzt dem gespeicherten Plan: nur der Snapshot wird neu aufgebaut.
        sync()
    }

    /// Opens the items of the stop left last and makes that stop the active one again; the other stops keep their order.
    func reopenLastLeftStop() {
        guard let activeListID, let stop = lastLeftStop else { return }
        lastLeftStop = nil
        listManager.markItems(stop.itemIDs, in: activeListID, status: .open)
        sync(event: .stopReopened(id: stop.id))
    }

    // MARK: - Planung

    private func planningStart() -> SIMD2<Float>? {
        ShoppingStopResolver.planningStart(position: beaconManager.userPosition, layoutElements: storeContext.floor.elements)
    }

    private func apply(
        event: ShoppingSyncEvent,
        resolved: ResolvedShoppingList,
        list: ShoppingList
    ) {
        func fullPlan(from start: SIMD2<Float>? = nil) -> [NavigationStop] {
            ShoppingStopResolver.orderedStops(
                resolved.stops,
                start: start ?? planningStart(),
                graph: storeContext.navigationGraph,
                mode: routeMode
            ).map(\.navigationStop)
        }

        /// A tour that has to be started again (app start) goes on from the shelf finished last.
        func startTour() {
            let left = lastLeftShelf(resolved, list: list)
            let start = beaconManager.userPosition == nil ? left.map { SIMD2<Float>($0.mapPoint) } : nil
            navigationSession.startTour(plan: fullPlan(from: start), after: left?.navigationStop)
        }

        switch event {
        case .routeModeToggled:
            if navigationSession.mode == .tour {
                navigationSession.routeModeToggled(plan: fullPlan())
            } else {
                navigationSession.startTour(plan: fullPlan())
            }
        case .replanRequested:
            if navigationSession.mode == .tour {
                navigationSession.replanRequested(plan: fullPlan())
            } else {
                navigationSession.startTour(plan: fullPlan())
            }
        case .layoutChanged:
            guard navigationSession.mode == .tour else {
                startTour()
                return
            }
            navigationSession.layoutChanged(plan: fullPlan())
        case .stopReopened(let id):
            navigationSession.stopReopened(id: id, stops: resolved.stops.map(\.navigationStop))
        case .listChanged:
            guard navigationSession.mode == .tour else {
                startTour()
                return
            }
            let planStops = resolved.stops.map(\.planStop)
            let entrance = ShoppingStopResolver.entrancePoint(in: storeContext.floor.elements)
            let projected = beaconManager.userPosition.map { SIMD2<Float>($0) }
            if let plan = TourPlanner.planAfterListChange(
                resolved: planStops,
                storedPlanIDs: navigationSession.plan.map(\.id),
                activeStopID: navigationSession.activeStopID,
                projectedStart: projected,
                entranceStart: entrance,
                graph: storeContext.navigationGraph,
                mode: routeMode.planningMode
            ) {
                navigationSession.listChanged(plan: plan.map(\.navigationStop))
            }
        }
    }

    /// Shelf of the item finished last on this tour that has nothing open any more.
    private func lastLeftShelf(_ resolved: ResolvedShoppingList, list: ShoppingList) -> ShoppingStop? {
        for finished in resolved.completedItems {
            var probe = list
            var item = finished
            item.status = .open
            probe.items = [item]
            let shelf = ShoppingStopResolver.resolve(
                for: probe, layoutElements: storeContext.floor.elements, storeCode: storeContext.activeStoreCode
            ).stops.first
            if let shelf, !resolved.stops.contains(where: { $0.id == shelf.id }) { return shelf }
        }
        return nil
    }

    /// Snapshot aus dem gespeicherten Plan der Session: gleiche Reihenfolge, aktiver Stopp zuerst.
    private func storedSnapshot(
        resolved: ResolvedShoppingList
    ) -> ShoppingRouteSnapshot {
        let byID = Dictionary(resolved.stops.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var ordered = navigationSession.plan.compactMap { byID[$0.id] }
        let plannedIDs = Set(ordered.map(\.id))
        ordered.append(contentsOf: resolved.stops.filter { !plannedIDs.contains($0.id) })
        return ShoppingStopResolver.makeSnapshot(from: resolved, routeMode: routeMode, orderedStops: ordered)
    }

    private func persistEarlierItems() {
        if let activeListID {
            defaults.set([activeListID.uuidString: earlierItemIDs.map(\.uuidString)], forKey: Self.earlierItemsKey)
        } else {
            defaults.removeObject(forKey: Self.earlierItemsKey)
        }
    }

    private func persistState() {
        persistGeneration += 1
        let repository = repository
        let activeListID = activeListID
        let routeMode = routeMode
        let generation = persistGeneration
        let previous = lastSend
        lastSend = Task {
            await previous?.value
            await repository.setSession(activeTourListID: activeListID, routeMode: routeMode, generation: generation)
        }
    }

    /// Wartet, bis alle Zustandsaenderungen beim Repository angekommen sind (vor `ShoppingListManager.flush()`).
    func drainPendingWrites() async {
        await lastSend?.value
    }
}
