import Foundation

/// `GET /mobile/stores/{storeId}/offers`: Aktionen, die heute (Europe/Vienna) im Markt gelten (EP-45).
/// Die Antwort wird als `RawJSON` geliefert und tolerant mit `StoreOffersResponse.decode(from:)` gelesen.
public struct StoreOffersEndpoint: Endpoint {
    public typealias Response = RawJSON
    public let storeID: UUID

    public init(storeID: UUID) {
        self.storeID = storeID
    }

    public var method: HTTPMethod { .get }
    public var path: String { "/mobile/stores/\(storeID.uuidString.lowercased())/offers" }
    public var timeout: Duration { .seconds(10) }
    public var retry: RetryPolicy { .idempotentRead }
}
