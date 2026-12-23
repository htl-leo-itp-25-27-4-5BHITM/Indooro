import IndooroNetworking
import XCTest
@testable import MCindooroApp

/// When the store picker shows: first launch, restored store, failed restore, change and cancel.
@MainActor
final class StorePickerTests: XCTestCase {
    private var client: FakeAPIClient!
    private var dependencies: AppDependencies!

    override func setUp() async throws {
        client = FakeAPIClient()
        client.answers[StoreFixtures.layoutPath(StoreFixtures.storeA)] = .success(StoreFixtures.layout(["310/1"]))
        dependencies = .preview
        dependencies.apiClient = client
    }

    /// A model of an earlier run that chose store A.
    private func chooseStoreA() async {
        await AppModel(dependencies: dependencies).selectStore(StoreFixtures.storeA).value
    }

    func testFirstLaunchShowsThePickerAndItCannotBeCancelled() {
        let model = AppModel(dependencies: dependencies)
        XCTAssertFalse(model.router.isStorePickerPresented)
        model.start()
        XCTAssertTrue(model.router.isStorePickerPresented)
        model.cancelStorePicker()
        XCTAssertTrue(model.router.isStorePickerPresented)
    }

    func testRestoredStoreShowsNoPicker() async {
        await chooseStoreA()
        let model = AppModel(dependencies: dependencies)
        model.start()
        XCTAssertFalse(model.router.isStorePickerPresented)
        let restored = await eventually { model.storeContext.activeStore?.storeCode == "A-1" }
        XCTAssertTrue(restored)
        XCTAssertFalse(model.router.isStorePickerPresented)
    }

    func testFailedRestoreWithoutCopyShowsThePickerWithTheMessage() async {
        await chooseStoreA()
        client.answers = [:]
        dependencies.layoutCache = StoreFixtures.temporaryCache()
        let model = AppModel(dependencies: dependencies)
        model.start()
        let shown = await eventually { model.router.isStorePickerPresented }
        XCTAssertTrue(shown)
        XCTAssertNotNil(model.storeContext.selectionErrorMessage)
    }

    func testChangeCanBeCancelledAndKeepsTheStore() async {
        await chooseStoreA()
        let model = AppModel(dependencies: dependencies)
        model.start()
        let restored = await eventually { model.storeContext.activeStore != nil }
        XCTAssertTrue(restored)
        model.openStorePicker()
        XCTAssertTrue(model.router.isStorePickerPresented)
        model.cancelStorePicker()
        XCTAssertFalse(model.router.isStorePickerPresented)
        XCTAssertEqual(model.storeContext.activeStore?.storeCode, "A-1")
    }
}
