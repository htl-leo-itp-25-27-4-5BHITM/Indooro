import XCTest
@testable import IndooroNetworking

/// add-shopper-list-refresh-by-ids: URL building of `GET /products/by-ids`. Pure, no network.
/// Not run on Linux (IndooroNetworking is Apple-only): unverified until a macOS run.
final class ProductsByIdsEndpointTests: XCTestCase {
    private let env = APIEnvironment(baseURL: URL(string: "https://example.test/api")!)
    private let storeUUID = UUID(uuidString: "AD61389A-7486-48FA-AFA2-9B5E4132F6A8")!

    private func query(_ endpoint: ProductsByIdsEndpoint) throws -> [String] {
        let request = try endpoint.urlRequest(environment: env)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/api/products/by-ids")
        return (URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { "\($0.name)=\($0.value ?? "")" }
    }

    func testIdsAreDistinctSortedAndJoined() throws {
        XCTAssertEqual(try query(ProductsByIdsEndpoint(ids: [7, 3, 3], storeCode: "S1")), ["ids=3,7", "storeCode=S1"])
    }

    func testStoreIdThenStoreCodeTrimmed() throws {
        let q = try query(ProductsByIdsEndpoint(ids: [1], storeID: storeUUID, storeCode: "  S1 "))
        XCTAssertEqual(q, ["ids=1", "storeId=\(storeUUID.uuidString)", "storeCode=S1"])
    }

    func testNoStoreParametersWhenAbsent() throws {
        XCTAssertEqual(try query(ProductsByIdsEndpoint(ids: [1], storeCode: " ")), ["ids=1"])
    }

    func testHundredIdsAreAccepted() {
        XCTAssertEqual(ProductsByIdsEndpoint(ids: Array(1...100)).ids.count, 100)
    }

    func testRetryPolicyAndTimeout() {
        let endpoint = ProductsByIdsEndpoint(ids: [1])
        XCTAssertEqual(endpoint.timeout, .seconds(10))
        XCTAssertEqual(endpoint.retry, .interactiveRead)
        XCTAssertEqual(endpoint.method, .get)
    }
}
