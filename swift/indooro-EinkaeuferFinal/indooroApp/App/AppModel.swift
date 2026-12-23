import Combine
import IndooroModels
import IndooroNavigation
import IndooroNetworking
import Observation
import SwiftUI

/// Creates every store of the app once and connects them. Views read the stores and call the intents below; no view
/// wires two stores together. This class keeps no fact of its own (design.md of rebuild-ios-shopper-experience,
/// decisions 1 and 2).
///
/// The stores are `ObservableObject`s: a view that shows their values takes them as `@ObservedObject`, because reading
/// them through `AppModel` alone does not redraw the view.
@Observable
@MainActor
final class AppModel {
    nonisolated deinit {}

    let router = AppRouter()
    /// The only API client of the app.
    let apiClient: any APIClientProtocol
    let storeContext: StoreContext
    let beaconManager: BeaconManager
    let navigationSession: NavigationSession
    let listManager: ShoppingListManager
    let sessionManager: ShoppingSessionManager
    let planningSearch: ProductSearchStore
    let mapSearch: ProductSearchStore
    let recipeStore: RecipeStore
    let studyStore: StudySessionStore
    let upsellModel: UpsellModel
    @ObservationIgnored private let listRefresher: ShoppingListRefresher

    #if DEBUG
    @ObservationIgnored let simulatedWalk: SimulatedWalk
    #endif

    @ObservationIgnored private var subscriptions: Set<AnyCancellable> = []
    /// False until `start()` ran; the root shows nothing of the app before that.
    private(set) var hasStarted = false

    init(dependencies: AppDependencies, studyStore: StudySessionStore? = nil) {
        let client = dependencies.apiClient
        apiClient = client
        storeContext = StoreContext(client: client, cache: dependencies.layoutCache, defaults: dependencies.defaults)
        beaconManager = BeaconManager(storeContext: storeContext, dependencies: dependencies)
        navigationSession = NavigationSession(beaconManager: beaconManager, storeContext: storeContext)
        listManager = ShoppingListManager(repository: dependencies.shoppingRepository)
        sessionManager = ShoppingSessionManager(
            listManager: listManager, storeContext: storeContext, beaconManager: beaconManager,
            navigationSession: navigationSession, repository: dependencies.shoppingRepository,
            defaults: dependencies.defaults
        )
        planningSearch = ProductSearchStore(client: client)
        mapSearch = ProductSearchStore(client: client)
        recipeStore = RecipeStore(client: client)
        self.studyStore = studyStore ?? StudySessionStore(enabled: AppEnvironment.isStudyModeEnabled)
        upsellModel = UpsellModel(client: client)
        listRefresher = ShoppingListRefresher(
            listManager: listManager, storeContext: storeContext, sessionManager: sessionManager, client: client
        )
        #if DEBUG
        simulatedWalk = SimulatedWalk(beaconManager: beaconManager, navigationSession: navigationSession)
        #endif
        connect()
    }

    /// First appearance of the app: opens the last store and continues a stored tour. Further calls do nothing.
    /// Without a stored store the picker is the first screen; with one it shows only if the restore fails.
    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        let restore = storeContext.restoreLastStore()
        sessionManager.sync()
        if storeContext.loadingStore == nil {
            presentStorePicker(animated: false)
        } else {
            Task {
                await restore.value
                presentStorePickerIfNoStore()
            }
        }
    }

    // MARK: - Store

    /// Opens `store` and closes the store picker once its floor plan is active. If loading fails, the previous store
    /// stays active, the picker stays open and `storeContext.selection` carries the message.
    @discardableResult
    func selectStore(_ store: MobileStoreSummary) -> Task<Void, Never> {
        let load = storeContext.select(store)
        return Task {
            await load.value
            if storeContext.activeStore?.id == store.id, storeContext.selection == .ready { closeStorePicker() }
        }
    }

    /// The shopper wants to change the store. The shown product stays until another store is active.
    func openStorePicker() {
        presentStorePicker()
    }

    /// Closes the picker without a choice; only possible while a store is active.
    func cancelStorePicker() {
        guard storeContext.activeStore != nil else { return }
        closeStorePicker()
    }

    /// „Filiale erkannt – öffnen?“ answered with „Öffnen“.
    func openSuggestedStore() {
        guard let store = beaconManager.suggestedStore else { return }
        beaconManager.dismissSuggestedStore()
        selectStore(store)
    }

    /// The map tab came on screen: without a store there is no map to show. The store list is needed for QR codes
    /// of other stores.
    func mapAppeared() {
        openMapIfRequested()
        presentStorePickerIfNoStore()
        guard storeContext.stores.isEmpty else { return }
        Task { await storeContext.refreshStores() }
    }

    // MARK: - Single product

    /// Shows `product` on the map. Ends a running tour, because the map has one goal at a time.
    func show(product: Product) {
        stopTour()
        router.showOnMap(product)
        mapSearch.clearSearch()
        navigateToTarget()
    }

    /// „Route starten“ for a single product.
    func startRoute(to product: Product) {
        if router.targetProduct != product || sessionManager.isActive {
            show(product: product)
        } else {
            navigateToTarget()
        }
        withAnimation { router.targetGuidance.start(product) }
    }

    /// „Route beenden“: the product stays marked on the map.
    func stopRoute() {
        withAnimation { router.targetGuidance.end() }
    }

    func clearTarget() {
        withAnimation { router.targetProduct = nil }
        navigateToTarget()
    }

    // MARK: - Shopping list

    /// Adds `product` to the selected list.
    func add(product: Product) {
        _ = listManager.addProduct(product, to: listManager.selectedList?.id)
    }

    /// A list is on screen: its places are looked up again if that is due.
    func listOpened(_ listID: UUID) {
        listRefresher.refresh(listID: listID)
    }

    /// Open item becomes done, every other item becomes open again. Without `listID`: list on tour, else selected list.
    func toggleItem(_ item: ShoppingListItem, in listID: UUID? = nil) {
        setStatus(item.status == .open ? .done : .open, of: item, in: listID)
    }

    /// The shopper could not find the item: it leaves the tour.
    func markItemNotFound(_ item: ShoppingListItem, in listID: UUID? = nil) {
        setStatus(.missing, of: item, in: listID)
    }

    func deleteList(_ listID: UUID) {
        if sessionManager.activeListID == listID { stopTour() }
        listManager.deleteList(listID)
    }

    // MARK: - Tour

    func startTour(listID: UUID) {
        listManager.selectList(listID)
        upsellModel.resetSession()
        router.openMapForShoppingSession()
        mapSearch.clearSearch()
        planningSearch.clearSearch()
        sessionManager.startSession(for: listID)
        listRefresher.refresh(listID: listID)
        openMapIfRequested()
        presentStorePickerIfNoStore()
    }

    func stopTour() {
        upsellModel.clearPrompt(reason: "stop_shopping_session")
        sessionManager.stopSession()
    }

    /// `stopID`: the stop the tapped control was drawn for. A late second tap names a stop that is no longer current
    /// and does nothing.
    func completeCurrentStop(ifStill stopID: String? = nil) {
        let stop = sessionManager.snapshot?.currentStop
        guard stopID == nil || stopID == stop?.id else { return }
        sessionManager.markCurrentStopDone()
        offerSuggestion(after: stop)
    }

    func skipCurrentStop(ifStill stopID: String? = nil) {
        let stop = sessionManager.snapshot?.currentStop
        guard stopID == nil || stopID == stop?.id else { return }
        sessionManager.skipCurrentStop()
        offerSuggestion(after: stop)
    }

    /// „Rückgängig“: the items of the stop left last are open again and that stop is the current one, also after the
    /// last stop of the tour. `sessionManager.lastLeftStop` says whether there is something to undo.
    func undoLastStopCompletion() {
        upsellModel.clearPrompt(reason: "stop_reopened")
        sessionManager.reopenLastLeftStop()
    }

    /// „Bist du bei …?“ answered with „Ja, erledigt“.
    func confirmArrival(ifStill stopID: String? = nil) {
        guard stopID == nil || stopID == sessionManager.snapshot?.currentStop?.id else { return }
        if navigationSession.acceptArrivalSuggestion() != nil { completeCurrentStop() }
    }

    func rejectArrival() {
        navigationSession.rejectArrivalSuggestion()
    }

    func toggleRouteMode() {
        sessionManager.toggleRouteMode()
    }

    func replan() {
        sessionManager.replan()
    }

    // MARK: - Positioning mode

    /// „Simulation“ (DEBUG builds only) is refused while a recording or a study task runs.
    func setTrackingMode(_ mode: TrackingMode) {
        #if DEBUG
        if mode == .simulated, !canSimulate { return }
        let endsSimulation = beaconManager.trackingMode == .simulated && mode != .simulated
        #endif
        beaconManager.setTrackingMode(mode)
        #if DEBUG
        if beaconManager.trackingMode == .simulated { simulatedWalk.start() } else { simulatedWalk.stop() }
        if endsSimulation { planFromTheFloor(forgettingPosition: true) }
        #endif
    }

    /// A study task measures real shopping, so it ends the simulation first.
    func startStudyTask(no: Int) throws {
        #if DEBUG
        if beaconManager.trackingMode == .simulated { setTrackingMode(.debugNoBeacons) }
        #endif
        try studyStore.start(taskNo: no, positioningMode: beaconManager.trackingMode == .beacon ? "mit_ortung" : "ohne_ortung")
    }

    #if DEBUG
    var canSimulate: Bool { beaconManager.canSimulate && studyStore.running == nil }
    #endif

    // MARK: - Suggestions (full profile only)

    func acceptSuggestion(_ suggestion: UpsellSuggestion, prompt: UpsellPrompt) {
        _ = listManager.addProduct(suggestion.product.product, to: prompt.listID, addedFromUpsell: true)
        upsellModel.accept(suggestion, prompt: prompt)
    }

    /// Prepares suggestions for a list that is shown but not on tour.
    func preloadSuggestions(for list: ShoppingList) {
        guard sessionManager.activeListID != list.id else { return }
        upsellModel.preloadPlan(
            for: list, stops: [], unresolvedItems: [], store: storeContext.activeStore, source: "shopping_list"
        )
    }

    // MARK: - App events

    /// Lists are written with a delay of 300 ms; leaving the app writes them at once.
    func saveNow() async {
        await sessionManager.drainPendingWrites()
        await listManager.flush()
    }

    func featureProfileChanged() {
        upsellModel.resetSession()
        if !AppEnvironment.allowsExtendedFeatures && router.selectedSection == .recipes { router.open(.shopping) }
    }

    func receiveShoppingTransfer(_ url: URL) {
        router.receiveShoppingTransfer(Result { try ShoppingTransferService.loadPackage(from: url) })
    }

    // MARK: - Wiring

    private func connect() {
        listManager.activeStoreCode = { [weak storeContext] in storeContext?.activeStoreCode }
        storeContext.layoutChanges
            .sink { [weak self] previous in self?.activeLayoutChanged(from: previous) }
            .store(in: &subscriptions)
        // The next two publishers send before the property changes, so the work waits for the next main-queue turn.
        storeContext.$stores.dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.openMapIfRequested() }
            .store(in: &subscriptions)
        sessionManager.$snapshot
            .map { [$0?.listID.uuidString, $0?.currentStop?.id] }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.preloadTourSuggestions() }
            .store(in: &subscriptions)
        // The lists are already changed when `revision` is sent, so the tour follows without a frame in between.
        listManager.$revision.dropFirst()
            .sink { [weak self] _ in
                guard let self, sessionManager.isActive else { return }
                sessionManager.sync()
            }
            .store(in: &subscriptions)

        for search in [planningSearch, mapSearch] {
            search.storeProvider = { [weak storeContext] in storeContext?.activeStore }
            search.$errorMessage
                .removeDuplicates()
                .compactMap(\.self)
                .sink { [weak studyStore] in studyStore?.recordError($0) }
                .store(in: &subscriptions)
        }

        studyStore.onStartAppTask = { [weak self] task in
            guard let self else { return }
            router.isStudySessionPresented = false
            router.pendingLastStoreLayoutOpenRequest = UUID()
            show(product: Product(id: task.productId, name: task.productName, price: 0, layoutCode: task.layoutCode ?? ""))
            openMapIfRequested()
        }
        studyStore.counterSnapshot = { [weak navigationSession] in navigationSession?.studyCounters ?? StudyCounters() }
    }

    /// Everything that depends on the floor follows here, in this order, before any view draws the new floor.
    ///
    /// A tour and a single target belong to one store: another store ends both. The list keeps its open and done
    /// items; its places are looked up again for the new store.
    private func activeLayoutChanged(from previous: ActiveLayout?) {
        guard let layout = storeContext.layout else { return }
        let isOtherStore = previous?.store?.id != layout.store?.id
        if isOtherStore, previous?.store != nil {
            router.targetProduct = nil
            if sessionManager.isActive { stopTour() }
        }
        for search in [planningSearch, mapSearch] { search.setActiveStore(code: storeContext.activeStoreCode) }

        if let store = layout.store, layout.origin == .manual {
            upsellModel.authorizePlanPreloading(for: store, reason: "manual_store_tap")
        }
        planFromTheFloor(forgettingPosition: isOtherStore)
        if isOtherStore {
            // A tour can start without a store; its list may not be the selected one.
            for listID in Set([sessionManager.activeListID, listManager.selectedList?.id].compactMap(\.self)) {
                listRefresher.refresh(listID: listID)
            }
        }
        if sessionManager.isActive { preloadTourSuggestions() }

        openMapIfRequested()
        // A detected store (profile `full`) answers the question of the picker.
        if layout.store != nil, layout.origin == .beacon { closeStorePicker() }
    }

    /// Tour or single target planned again on the active floor.
    private func planFromTheFloor(forgettingPosition: Bool) {
        navigationSession.useActiveLayout(forgettingPosition: forgettingPosition)
        if sessionManager.isActive {
            sessionManager.sync(event: .layoutChanged)
        } else if router.targetProduct != nil {
            navigateToTarget()
        }
    }

    /// Route to the shelf of the shown product; without a product or without a shelf there is no target.
    private func navigateToTarget() {
        guard !sessionManager.isActive else { return }
        guard let product = router.targetProduct,
              let shelf = storeContext.floor.elements.first(where: { $0.matchesProductLayoutCode(product.layoutCode) }) else {
            navigationSession.clearTarget()
            return
        }
        navigationSession.setSingleTarget(
            CGPoint(x: shelf.x + (shelf.width ?? 1) / 2, y: shelf.y + (shelf.height ?? 1) / 2)
        )
    }

    /// A started tour asks for the map. Without a store yet, the only released store is opened; with several, the
    /// request waits until the shopper picked one.
    private func openMapIfRequested() {
        guard router.pendingLastStoreLayoutOpenRequest != nil else { return }
        if storeContext.activeStore != nil {
            router.pendingLastStoreLayoutOpenRequest = nil
            closeStorePicker()
        } else if storeContext.stores.count == 1 {
            selectStore(storeContext.stores[0])
        }
    }

    private func presentStorePickerIfNoStore() {
        if storeContext.activeStore == nil, storeContext.loadingStore == nil { presentStorePicker() }
    }

    private func presentStorePicker(animated: Bool = true) {
        var transaction = Transaction(animation: animated ? .snappy(duration: 0.28) : nil)
        transaction.disablesAnimations = !animated
        withTransaction(transaction) { router.isStorePickerPresented = true }
    }

    private func closeStorePicker() {
        guard router.isStorePickerPresented else { return }
        withAnimation(.snappy(duration: 0.28)) { router.isStorePickerPresented = false }
    }

    private func setStatus(_ status: ShoppingListItemStatus, of item: ShoppingListItem, in listID: UUID?) {
        guard let listID = listID ?? sessionManager.activeListID ?? listManager.selectedList?.id else { return }
        // The last open item of the current stop leaves the stop, with „Rückgängig“ like „Alles gefunden“.
        if status != .open, listID == sessionManager.activeListID, let stop = sessionManager.snapshot?.currentStop,
           stop.itemIDs == [item.id] {
            sessionManager.advanceCurrentStop(status: status)
            offerSuggestion(after: stop)
            return
        }
        listManager.updateItemStatus(item.id, in: listID, status: status)
        // An item opened again may still carry the place of another store.
        if status == .open { listRefresher.refresh(listID: listID) }
        guard status != .open, item.productID != nil, let list = listManager.list(with: listID) else { return }
        upsellModel.showOpportunity(
            opportunityId: UpsellModel.itemOpportunityId(for: item), checkedItems: [item], list: list,
            store: storeContext.activeStore, source: "shopping_list"
        )
        preloadSuggestions(for: list)
    }

    private func offerSuggestion(after stop: ShoppingStop?) {
        guard let stop, let list = listManager.list(with: sessionManager.activeListID) else { return }
        upsellModel.showOpportunity(
            opportunityId: UpsellModel.stationOpportunityId(for: stop), checkedItems: stop.items, list: list,
            store: storeContext.activeStore, source: "shopping_session"
        )
        preloadTourSuggestions()
    }

    private func preloadTourSuggestions() {
        guard sessionManager.isActive, let list = listManager.list(with: sessionManager.activeListID) else { return }
        upsellModel.preloadPlan(
            for: list, stops: sessionManager.snapshot?.orderedStops ?? [],
            unresolvedItems: sessionManager.snapshot?.unresolvedItems ?? [],
            store: storeContext.activeStore, source: "shopping_session"
        )
    }
}
