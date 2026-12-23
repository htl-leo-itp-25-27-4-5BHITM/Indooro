import Combine
import Foundation
import IndooroModels
import IndooroNavigation
import IndooroNetworking
import IndooroPersistence

/// Who chose the active store.
enum StoreSelectionOrigin: Equatable, Sendable {
    /// The shopper picked it (list, map pin, QR code, confirmed suggestion).
    case manual
    /// Last manual choice, taken over at launch.
    case restored
    /// Beacon detection (profile `full` only).
    case beacon
}

/// Load state of the store list.
enum StoreListState: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case failed(message: String)
}

/// Load state of the store selection. The active store itself is `StoreContext.activeStore`: while another
/// store is loading, and after a failure, the previous store and floor stay active.
enum StoreSelectionState: Equatable, Sendable {
    case none
    case loading(MobileStoreSummary)
    case ready
    case failed(MobileStoreSummary, message: String)
}

/// Where the active floor plan comes from.
enum LayoutSource: Equatable, Sendable {
    case server
    /// The server sent a standard or older plan because the store has no current one.
    case substitute
    case offlineCopy(savedAt: Date)
    case bundle
}

/// Everything that belongs to one applied floor plan. It is replaced as one value, so store, floor,
/// graph and revision can never belong to different layouts.
struct ActiveLayout {
    let store: MobileStoreSummary?
    let origin: StoreSelectionOrigin?
    let source: LayoutSource
    /// Plan as received, including beacons.
    let data: LayoutData
    /// Plan without beacons, as map and planner use it.
    let floor: StoreFloor
    /// Walkable graph; carries the layout revision.
    let graph: LayoutGraphSnapshot

    var revision: Int { graph.revision }

    init(data: LayoutData, store: MobileStoreSummary?, origin: StoreSelectionOrigin?, source: LayoutSource, revision: Int) {
        self.store = store
        self.origin = origin
        self.source = source
        self.data = data
        floor = StoreFloor(
            elements: data.elements.filter { !$0.isBeacon },
            width: data.gridSize.width,
            height: data.gridSize.height
        )
        graph = LayoutGraphSnapshot(
            revision: revision,
            gridWidth: Int(floor.width),
            gridHeight: Int(floor.height),
            elements: floor.elements
        )
    }
}

/// The only owner of the store list, the active store, its floor plan, the layout revision and the
/// navigation graph. Everything else reads from here.
@MainActor
final class StoreContext: ObservableObject {
    nonisolated deinit {}

    @Published private(set) var stores: [MobileStoreSummary] = []
    @Published private(set) var listState: StoreListState = .idle
    @Published private(set) var selection: StoreSelectionState = .none
    /// `nil` only if even the bundled plan is missing.
    @Published private(set) var layout: ActiveLayout? {
        didSet { layoutChanges.send(oldValue) }
    }
    /// Sent after `layout` changed, with the previous value. Unlike `$layout`, every property here is already the new one.
    let layoutChanges = PassthroughSubject<ActiveLayout?, Never>()

    private let client: any APIClientProtocol
    private let cache: LayoutCacheStore
    private let defaults: UserDefaults
    /// Every load takes a new number; an answer with an old number is dropped.
    private var generation = 0
    private var revision = 0
    private var loadTask: Task<Void, Never>?
    private var loadingOrigin: StoreSelectionOrigin?

    init(client: any APIClientProtocol, cache: LayoutCacheStore, defaults: UserDefaults = .standard) {
        self.client = client
        self.cache = cache
        self.defaults = defaults
        applyBundledLayout()
    }

    // MARK: - Derived facts

    var activeStore: MobileStoreSummary? { layout?.store }

    /// Store code for product, recipe and study requests; `nil` without an active store.
    var activeStoreCode: String? { ProductEndpoint.normalizedStoreCode(activeStore?.storeCode) }

    var floor: StoreFloor { layout?.floor ?? StoreFloor(elements: [], width: 15, height: 20) }
    var layoutRevision: Int { layout?.revision ?? 0 }
    var navigationGraph: IndoorGraph? { layout?.graph.graph }
    var layoutSource: LayoutSource { layout?.source ?? .bundle }

    /// Beacon detection may suggest a store as long as the shopper has not chosen one in this run of the app.
    var acceptsStoreSuggestion: Bool {
        if loadingStore != nil { return loadingOrigin == .restored }
        return layout?.origin == nil || layout?.origin == .restored
    }

    var loadingStore: MobileStoreSummary? {
        if case .loading(let store) = selection { return store }
        return nil
    }

    var selectionErrorMessage: String? {
        if case .failed(_, let message) = selection { return message }
        return nil
    }

    var listErrorMessage: String? {
        if case .failed(let message) = listState { return message }
        return nil
    }

    /// Hint for the shopper when the plan is not the current one of the server.
    var layoutNotice: String? {
        switch layoutSource {
        case .server, .bundle: nil
        case .substitute: "Ersatzplan (kein aktueller Marktplan)"
        case .offlineCopy(let savedAt): "Offline-Kopie vom \(Self.offlineCopyDateFormatter.string(from: savedAt))"
        }
    }

    private static let offlineCopyDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_AT")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: - Store list

    func refreshStores() async {
        guard listState != .loading else { return }
        listState = .loading
        switch await client.sendResult(ListStoresEndpoint().asRaw) {
        case .success(let raw):
            do {
                stores = try StoreResponseDecoder.stores(from: raw.data)
                listState = .loaded
            } catch {
                stores = []
                listState = .failed(message: String(localized: "Filialen konnten nicht gelesen werden."))
            }
        case .failure(let error):
            // The last list stays usable.
            listState = .failed(message: PilotHTTP.message(for: error))
        }
    }

    // MARK: - Selection

    /// Loads the plan of `store` and makes it the active store. Server first, offline copy second; if both
    /// fail, `selection` is `.failed` and the previous store and floor stay active.
    /// A second call for the store that is already loading joins the running load; a call for another
    /// store replaces it. The returned task ends when this load is decided.
    @discardableResult
    func select(_ store: MobileStoreSummary, origin: StoreSelectionOrigin = .manual) -> Task<Void, Never> {
        if loadingStore?.id == store.id, loadingOrigin == origin, let loadTask { return loadTask }
        let generation = beginLoad()
        loadingOrigin = origin
        selection = .loading(store)
        let task = Task { await loadStore(store, origin: origin, generation: generation) }
        loadTask = task
        return task
    }

    /// Launch: the last chosen store, or the default plan of the server if there is none.
    @discardableResult
    func restoreLastStore() -> Task<Void, Never> {
        guard let store = lastSelectedStore() else {
            let generation = beginLoad()
            return Task { await loadDefaultLayout(generation: generation) }
        }
        return select(store, origin: .restored)
    }

    /// The beacon that activated the store no longer belongs to one. A store the shopper chose stays.
    func leaveDetectedStore() {
        guard layout?.origin == .beacon, loadingStore == nil else { return }
        let generation = beginLoad()
        selection = .none
        Task { await loadDefaultLayout(generation: generation) }
    }

    private func beginLoad() -> Int {
        generation += 1
        return generation
    }

    private func isCurrent(_ generation: Int) -> Bool {
        if generation == self.generation { return true }
        AppLog.network.debug("Layout answer dropped: outdated generation")
        return false
    }

    private func loadStore(_ store: MobileStoreSummary, origin: StoreSelectionOrigin, generation: Int) async {
        let result = await client.sendResult(StoreLayoutEndpoint(storeID: store.id))
        guard isCurrent(generation) else { return }

        let message: String
        switch result {
        case .success(let raw):
            if let answer = try? StoreResponseDecoder.storeLayout(from: raw.data) {
                apply(answer.layout, store: store, origin: origin, source: answer.isFallback ? .substitute : .server)
                cache.save(raw.data, storeID: store.id.uuidString)
                rememberLastSelected(store)
                return
            }
            message = String(localized: "Der Marktplan konnte nicht gelesen werden.")
        case .failure(let error):
            message = PilotHTTP.message(for: error)
        }

        AppLog.network.error("Store layout failed: \(message, privacy: .public)")
        if let copy = cache.load(storeID: store.id.uuidString),
           let answer = try? StoreResponseDecoder.storeLayout(from: copy.data) {
            apply(answer.layout, store: store, origin: origin, source: .offlineCopy(savedAt: copy.savedAt))
            rememberLastSelected(store)
            return
        }
        selection = .failed(store, message: message)
    }

    // MARK: - Plan without a store

    /// Order: server, offline copy, latest saved version on the server, bundled plan.
    private func loadDefaultLayout(generation: Int) async {
        let current = await client.sendResult(CurrentLayoutEndpoint())
        guard isCurrent(generation) else { return }
        if case .success(let raw) = current, let layout = try? StoreResponseDecoder.layout(from: raw.data) {
            apply(layout, store: nil, origin: nil, source: .server)
            cache.save(raw.data, storeID: nil)
            return
        }

        if let copy = cache.load(storeID: nil), let layout = try? StoreResponseDecoder.layout(from: copy.data) {
            apply(layout, store: nil, origin: nil, source: .offlineCopy(savedAt: copy.savedAt))
            return
        }

        if let layout = await latestSavedVersion() {
            guard isCurrent(generation) else { return }
            apply(layout, store: nil, origin: nil, source: .substitute)
            return
        }
        guard isCurrent(generation) else { return }
        applyBundledLayout()
    }

    private func latestSavedVersion() async -> LayoutData? {
        guard case .success(let history) = await client.sendResult(LayoutHistoryEndpoint(limit: 1)),
              let version = try? StoreResponseDecoder.history(from: history.data).first,
              case .success(let raw) = await client.sendResult(LayoutVersionEndpoint(layoutID: version.layoutId)) else {
            return nil
        }
        return try? StoreResponseDecoder.layout(from: raw.data)
    }

    private func applyBundledLayout() {
        guard let url = Bundle.main.url(forResource: "layout", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let layout = try? JSONDecoder().decode(LayoutData.self, from: data) else {
            AppLog.network.error("Bundled layout is missing or unreadable")
            return
        }
        apply(layout, store: nil, origin: nil, source: .bundle)
    }

    private func apply(_ data: LayoutData, store: MobileStoreSummary?, origin: StoreSelectionOrigin?, source: LayoutSource) {
        revision += 1
        // `selection` last: whoever sees `.ready` also sees the new store.
        layout = ActiveLayout(data: data, store: store, origin: origin, source: source, revision: revision)
        selection = store == nil ? .none : .ready
    }

    // MARK: - Last chosen store

    private static let lastStoreIDKey = "lastSelectedStoreID"
    private static let lastStoreSummaryKey = "lastSelectedStoreSummary"

    private func rememberLastSelected(_ store: MobileStoreSummary) {
        defaults.set(store.id.uuidString, forKey: Self.lastStoreIDKey)
        if let data = try? JSONEncoder().encode(PersistedStoreSummary(store)) {
            defaults.set(data, forKey: Self.lastStoreSummaryKey)
        }
    }

    private func lastSelectedStore() -> MobileStoreSummary? {
        guard let id = defaults.string(forKey: Self.lastStoreIDKey),
              let data = defaults.data(forKey: Self.lastStoreSummaryKey),
              let summary = try? JSONDecoder().decode(PersistedStoreSummary.self, from: data),
              summary.id.uuidString == id else { return nil }
        return summary.store
    }
}

/// `MobileStoreSummary` is only `Decodable`; this copy is written to `UserDefaults` for the next launch.
private struct PersistedStoreSummary: Codable {
    let id: UUID
    let storeCode: String
    let name: String
    let city: String
    let street: String?
    let zipCode: String?
    let country: String?
    let latitude: Double?
    let longitude: Double?

    init(_ store: MobileStoreSummary) {
        id = store.id
        storeCode = store.storeCode
        name = store.name
        city = store.city
        street = store.street
        zipCode = store.zipCode
        country = store.country
        latitude = store.latitude
        longitude = store.longitude
    }

    var store: MobileStoreSummary {
        MobileStoreSummary(
            id: id, storeCode: storeCode, name: name, city: city, street: street,
            zipCode: zipCode, country: country, latitude: latitude, longitude: longitude
        )
    }
}

/// Tolerant decoding of the store and layout answers (`ios-backend-integration`): plain values and the known envelopes.
private enum StoreResponseDecoder {
    private struct LayoutEnvelope: Decodable {
        let layout: LayoutData?
        let data: LayoutData?
        let current: LayoutData?
        let version: LayoutData?
    }

    private struct HistoryEnvelope: Decodable {
        let versions: [LayoutVersionSummary]?
        let history: [LayoutVersionSummary]?
        let items: [LayoutVersionSummary]?
        let data: [LayoutVersionSummary]?
    }

    private struct Unreadable: Error {}

    static func stores(from data: Data) throws -> [MobileStoreSummary] {
        let decoder = JSONDecoder.indooro
        if let stores = try? decoder.decode([MobileStoreSummary].self, from: data) { return stores }
        let envelope = try decoder.decode(MobileStoresEnvelope.self, from: data)
        return envelope.stores ?? envelope.items ?? envelope.data ?? []
    }

    /// Plan of one store with the `fallback` flag; plain plans without the flag are current ones.
    static func storeLayout(from data: Data) throws -> (layout: LayoutData, isFallback: Bool) {
        if let answer = try? JSONDecoder.indooro.decode(MobileLayoutResponse.self, from: data) {
            return (answer.layout, answer.fallback == true)
        }
        return (try layout(from: data), false)
    }

    static func layout(from data: Data) throws -> LayoutData {
        let decoder = JSONDecoder.indooro
        if let layout = try? decoder.decode(LayoutData.self, from: data) { return layout }
        let envelope = try decoder.decode(LayoutEnvelope.self, from: data)
        guard let layout = envelope.layout ?? envelope.data ?? envelope.current ?? envelope.version else { throw Unreadable() }
        return layout
    }

    static func history(from data: Data) throws -> [LayoutVersionSummary] {
        let decoder = JSONDecoder.indooro
        if let history = try? decoder.decode([LayoutVersionSummary].self, from: data) { return history }
        let envelope = try decoder.decode(HistoryEnvelope.self, from: data)
        return envelope.versions ?? envelope.history ?? envelope.items ?? envelope.data ?? []
    }
}
