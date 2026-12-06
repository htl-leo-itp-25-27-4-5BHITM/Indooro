import XCTest
@testable import IndooroNetworking

/// EP-80 task 3.1. Request shape only (no network); written on Linux, not compiled there (Apple-only target).
final class StoreOffersEndpointTests: XCTestCase {
    private let env = APIEnvironment(baseURL: URL(string: "https://example.test/api")!)
    private let storeUUID = UUID(uuidString: "AD61389A-7486-48FA-AFA2-9B5E4132F6A8")!

    func testPathMethodTimeoutAndRetry() throws {
        let endpoint = StoreOffersEndpoint(storeID: storeUUID)
        let request = try endpoint.urlRequest(environment: env)
        XCTAssertEqual(request.url?.absoluteString, "https://example.test/api/mobile/stores/ad61389a-7486-48fa-afa2-9b5e4132f6a8/offers")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertNil(request.httpBody)
        XCTAssertNil(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(request.timeoutInterval, 10)
        XCTAssertEqual(endpoint.retry, .idempotentRead)
    }
}
