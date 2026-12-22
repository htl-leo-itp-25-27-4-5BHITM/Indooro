import Foundation
import IndooroModels
import IndooroNetworking
import IndooroPersistence
@testable import MCindooroApp

/// API double for the stores: one answer per path, no network. `hold`/`release` decide the order of two answers.
@MainActor
final class FakeAPIClient: APIClientProtocol {
    var answers: [String: Result<Data, APIError>] = [:]
    private(set) var requestedPaths: [String] = []
    private var held: Set<String> = []
    private var waiting: [String: [CheckedContinuation<Void, Never>]] = [:]

    func hold(_ path: String) { held.insert(path) }

    func release(_ path: String) {
        held.remove(path)
        waiting.removeValue(forKey: path)?.forEach { $0.resume() }
    }

    func send<E: Endpoint>(_ endpoint: E) async throws(APIError) -> E.Response {
        let path = endpoint.path
        requestedPaths.append(path)
        if held.contains(path) {
            await withCheckedContinuation { waiting[path, default: []].append($0) }
        }
        let data = try (answers[path] ?? .failure(.offline)).get()
        guard let response = RawJSON(data: data) as? E.Response else { throw .decoding("FakeAPIClient answers RawJSON only") }
        return response
    }

    func fire<E: Endpoint>(_ endpoint: E) async {}
}

@MainActor
enum StoreFixtures {
    static let storeA = MobileStoreSummary(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000A")!, storeCode: "A-1", name: "Markt A", city: "Linz")
    static let storeB = MobileStoreSummary(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000B")!, storeCode: "B-1", name: "Markt B", city: "Wels")

    static func layoutPath(_ store: MobileStoreSummary) -> String { StoreLayoutEndpoint(storeID: store.id).path }

    /// 20 x 20 m, entrance at the bottom, one shelf of 4 x 1 m per code from left to right.
    static func layout(_ codes: [String], shop: String = "Plan", fallback: Bool = false) -> Data {
        let shelves = codes.enumerated().map { index, code in
            """
            {"id": \(index + 1), "type": "shelf", "x": \(1 + index * 6), "y": 4, "width": 4, "height": 1,
             "category": "\(code)", "label": "Regal \(code)"}
            """
        }
        let entrance = #"{"id": 99, "type": "entrance", "x": 9, "y": 18, "width": 2, "height": 1}"#
        return Data("""
        {"fallback": \(fallback), "layout": {"layoutId": "l", "shopName": "\(shop)", "gridSize": {"width": 20, "height": 20},
         "elements": [\((shelves + [entrance]).joined(separator: ","))]}}
        """.utf8)
    }

    static func temporaryCache() -> LayoutCacheStore {
        LayoutCacheStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    static func temporaryDefaults() -> UserDefaults {
        UserDefaults(suiteName: "StoreFixtures-\(UUID().uuidString)")!
    }
}

/// Lets queued main-actor work run until `condition` holds; no fixed waiting time.
@MainActor
func eventually(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<500 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(2))
    }
    return condition()
}
