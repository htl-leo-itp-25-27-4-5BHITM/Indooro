import IndooroModels
import IndooroNavigation
import IndooroNetworking
import XCTest
@testable import MCindooroApp

/// An answer of `GET /products/by-ids`.
enum ListRefreshAnswer {
    static func json(_ products: [Product]) -> Data { try! JSONEncoder().encode(products) }
}

/// One rule for "has this item a place in the active store" and the refresh by product ids behind it.
@MainActor
final class ListRefreshTests: XCTestCase {
    private var client: FakeAPIClient!
    private var model: AppModel!
    private let path = "/products/by-ids"

    private let bread = Product(id: 1, name: "Brot", price: 1, layoutCode: "310/1")
    private let milk = Product(id: 2, name: "Milch", price: 1, layoutCode: "320/1")
    /// Store B has its own place for milk and does not sell bread.
    private let milkInB = Product(id: 2, name: "Milch", price: 1, layoutCode: "340/1")

    override func setUp() async throws {
        client = FakeAPIClient()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeA)] = .success(StoreFixtures.layout(["310/1", "320/1"]))
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeB)] = .success(StoreFixtures.layout(["310/1", "340/1"]))
        var dependencies = AppDependencies.preview
        dependencies.apiClient = client
        model = AppModel(dependencies: dependencies)
        await model.selectStore(StoreFixtures.storeA).value
        model.add(product: bread)
        model.add(product: milk)
    }

    private var items: [ShoppingListItem] { model.listManager.selectedList?.items ?? [] }
    private func item(_ id: Int) throws -> ShoppingListItem { try XCTUnwrap(items.first { $0.productID == id }) }

    private func stops() throws -> ResolvedShoppingList {
        ShoppingStopResolver.resolve(
            for: try XCTUnwrap(model.listManager.selectedList), layoutElements: model.storeContext.floor.elements,
            storeCode: model.storeContext.activeStoreCode
        )
    }

    func testAnotherStoreAndBackRestoresThePlaces() async throws {
        client.answers[path] = .success(ListRefreshAnswer.json([milkInB]))
        await model.selectStore(StoreFixtures.storeB).value
        let moved = await eventually { (try? self.item(2).storeCode) == "B-1" }
        XCTAssertTrue(moved)
        XCTAssertEqual(try item(2).layoutCode, "340/1")
        // Not sold in B: the old place stays stored, but it is no place here, although B has a shelf with that code.
        XCTAssertEqual(try item(1).storeCode, "A-1")
        XCTAssertEqual(try item(1).layoutCode, "310/1")
        XCTAssertEqual(try stops().stops.map { $0.items.map(\.productID) }, [[2]])
        XCTAssertEqual(try stops().unresolvedItems.map(\.productID), [1])

        client.answers[path] = .success(ListRefreshAnswer.json([bread, milk]))
        await model.selectStore(StoreFixtures.storeA).value
        let restored = await eventually { (try? self.item(2).layoutCode) == "320/1" }
        XCTAssertTrue(restored)
        XCTAssertEqual(try stops().stops.count, 2)
    }

    func testOfflineKeepsTheItemsWithoutAPlace() async throws {
        client.answers[path] = .failure(.offline)
        await model.selectStore(StoreFixtures.storeB).value
        let asked = await eventually { self.client.requestedPaths.contains(self.path) }
        XCTAssertTrue(asked)
        XCTAssertEqual(items.map(\.storeCode), ["A-1", "A-1"])
        XCTAssertEqual(items.map(\.layoutCode), ["310/1", "320/1"])
        XCTAssertEqual(try stops().stops.count, 0)
        XCTAssertEqual(try stops().unresolvedItems.count, 2)
    }

    func testAnAnswerForAStoreThatIsNoLongerActiveIsDropped() async throws {
        client.answers[path] = .success(ListRefreshAnswer.json([bread, milk]))
        model.listOpened(try XCTUnwrap(model.listManager.selectedList?.id))
        let checked = await eventually { self.items.allSatisfy { $0.availabilityCheckedAt != nil } }
        XCTAssertTrue(checked)

        client.hold(path)
        await model.selectStore(StoreFixtures.storeB).value
        let asked = await eventually { self.client.requestedPaths.filter { $0 == self.path }.count == 2 }
        XCTAssertTrue(asked)
        await model.selectStore(StoreFixtures.storeA).value
        client.answers[path] = .success(ListRefreshAnswer.json([milkInB]))
        client.release(path)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(try item(2).storeCode, "A-1")
        XCTAssertEqual(try item(2).layoutCode, "320/1")
    }

    func testAnOldStoredItemWithoutStoreCodeBelongsToTheActiveStore() async throws {
        let stored = Data("""
        {"id": "\(UUID().uuidString)", "productID": 1, "name": "Brot", "layoutCode": "310/1", "quantity": 1,
         "status": "open", "addedAt": 0, "updatedAt": 0}
        """.utf8)
        let old = try JSONDecoder().decode(ShoppingListItem.self, from: stored)
        XCTAssertNil(old.storeCode)
        XCTAssertEqual(old.seen(inStore: "B-1").layoutCode, "310/1")
    }

    func testAddingAFinishedProductAgainOpensItsEntry() throws {
        let listID = try XCTUnwrap(model.listManager.selectedList?.id)
        for status in [ShoppingListItemStatus.done, .missing, .skipped] {
            model.listManager.updateItemQuantity(try item(2).id, in: listID, quantity: 3)
            model.listManager.updateItemStatus(try item(2).id, in: listID, status: status)
            model.add(product: milk)
            XCTAssertEqual(items.count, 2, status.rawValue)
            XCTAssertEqual(try item(2).status, .open)
            XCTAssertEqual(try item(2).quantity, 1)
        }
    }
}
