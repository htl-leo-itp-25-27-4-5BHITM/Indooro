import Foundation

/// What the coordinator needs from the app. The app implements it with `ShoppingListManager`, the API client and
/// the selected store; tests implement it with a stub. No networking or UI type appears here.
@MainActor
public protocol ShoppingListRefreshHost: AnyObject {
    func refreshList(id: UUID) -> ShoppingList?
    /// Identity of the selected store (e.g. store id or code); `nil` = no store, no request is made.
    var refreshStoreKey: String? { get }
    /// `GET /products/by-ids` for at most 100 ids and the given store; throws on any failure (offline, 404, 5xx,
    /// undecodable). The app decodes with the lossy product decoder.
    func fetchProducts(ids: [Int], storeKey: String) async throws -> [Product]
    /// Applies the answer to the list as it is now and persists once; `nil` if the list is gone.
    func applyRefresh(listID: UUID, products: [Product], now: Date) -> ShoppingListRefresh.Result?
    func isTourActive(listID: UUID) -> Bool
    /// A place change is a planning event: replan through the existing path.
    func replanAfterRefresh()
}

/// Orchestration of the list refresh (add-shopper-list-refresh-by-ids): throttle, sequential batches, generation
/// per list, store check, failure handling, replan rule. Pure Swift, tested on Linux.
@MainActor
public final class ShoppingListRefreshCoordinator {
    public enum Outcome: Equatable, Sendable {
        case noList
        case noStore
        case notDue
        /// Answer dropped: newer refresh started for the list or the selected store changed.
        case discarded
        /// No batch succeeded; nothing changed.
        case failed
        /// All batches succeeded; `changed` items got a new place or availability.
        case completed(changed: Int)
        /// A later batch failed; the results of the earlier batches were applied.
        case partial(changed: Int)
    }

    private weak var host: ShoppingListRefreshHost?
    private var generations: [UUID: Int] = [:]

    public init(host: ShoppingListRefreshHost) {
        self.host = host
    }

    /// Makes every running refresh of the list stale (e.g. list deleted).
    public func invalidate(listID: UUID) {
        generations[listID, default: 0] += 1
    }

    public func refreshIfDue(listID: UUID, now: Date = Date()) async -> Outcome {
        guard let host, let list = host.refreshList(id: listID) else { return .noList }
        guard let storeKey = host.refreshStoreKey else { return .noStore }
        guard ShoppingListRefresh.isDue(items: list.items, now: now, storeCode: storeKey) else { return .notDue }

        let ids = ShoppingListRefresh.productIDs(in: list)
        let generation = (generations[listID] ?? 0) + 1
        generations[listID] = generation

        var answered: [Product] = []
        var failed = false
        for batch in ShoppingListRefresh.batches(ids) {
            do {
                answered += try await host.fetchProducts(ids: batch, storeKey: storeKey)
            } catch {
                failed = true
                break
            }
            if isStale(listID: listID, generation: generation, storeKey: storeKey) { return .discarded }
        }
        if isStale(listID: listID, generation: generation, storeKey: storeKey) { return .discarded }
        if answered.isEmpty && failed { return .failed }

        guard let result = host.applyRefresh(listID: listID, products: answered, now: now) else { return .noList }
        if !result.changedItemIDs.isEmpty && host.isTourActive(listID: listID) {
            host.replanAfterRefresh()
        }
        let changed = result.changedItemIDs.count
        return failed ? .partial(changed: changed) : .completed(changed: changed)
    }

    private func isStale(listID: UUID, generation: Int, storeKey: String) -> Bool {
        generations[listID] != generation || host?.refreshStoreKey != storeKey
    }
}
