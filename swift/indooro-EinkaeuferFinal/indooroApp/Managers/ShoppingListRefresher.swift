import Foundation
import IndooroModels
import IndooroNetworking

/// Connects the refresh by product ids (`ShoppingListRefreshCoordinator`) with the lists, the active store and the
/// API: the items of a list get their places in the active store.
final class ShoppingListRefresher: ShoppingListRefreshHost {
    nonisolated deinit {}

    private let listManager: ShoppingListManager
    private let storeContext: StoreContext
    private let sessionManager: ShoppingSessionManager
    private let client: any APIClientProtocol
    private lazy var coordinator = ShoppingListRefreshCoordinator(host: self)

    init(
        listManager: ShoppingListManager, storeContext: StoreContext, sessionManager: ShoppingSessionManager,
        client: any APIClientProtocol
    ) {
        self.listManager = listManager
        self.storeContext = storeContext
        self.sessionManager = sessionManager
        self.client = client
    }

    /// Does nothing without a store or while nothing is due; a failed request changes nothing.
    func refresh(listID: UUID) {
        Task { _ = await coordinator.refreshIfDue(listID: listID) }
    }

    func refreshList(id: UUID) -> ShoppingList? {
        listManager.lists.first { $0.id == id }
    }

    var refreshStoreKey: String? { storeContext.activeStoreCode }

    func fetchProducts(ids: [Int], storeKey: String) async throws -> [Product] {
        let endpoint = try ProductsByIdsEndpoint(ids: ids, storeID: storeContext.activeStore?.id, storeCode: storeKey)
        return try ProductSearchStore.decodeProducts(from: try await client.send(endpoint).data)
    }

    func applyRefresh(listID: UUID, products: [Product], now: Date) -> ShoppingListRefresh.Result? {
        listManager.applyRefresh(listID: listID, products: products, now: now, storeCode: refreshStoreKey)
    }

    func isTourActive(listID: UUID) -> Bool {
        sessionManager.activeListID == listID
    }

    func replanAfterRefresh() {
        sessionManager.replan()
    }
}
