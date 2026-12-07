import Foundation
import IndooroModels

/// Codable copy of the store summary kept next to a stored package as `store.json` (design D2). The package
/// itself has no store name; this is client data like `meta.json`, not part of the verified set.
public struct OfflineStoreSummary: Codable, Equatable, Sendable {
    public static let currentSchema = 1

    public let schema: Int
    public let id: UUID
    public let storeCode: String
    public let name: String
    public let city: String
    public let address: String?
    public let street: String?
    public let zipCode: String?
    public let country: String?
    public let latitude: Double?
    public let longitude: Double?

    public init(id: UUID, storeCode: String, name: String, city: String, address: String? = nil, street: String? = nil,
                zipCode: String? = nil, country: String? = nil, latitude: Double? = nil, longitude: Double? = nil) {
        self.schema = Self.currentSchema
        self.id = id
        self.storeCode = storeCode
        self.name = name
        self.city = city
        self.address = address
        self.street = street
        self.zipCode = zipCode
        self.country = country
        self.latitude = latitude
        self.longitude = longitude
    }

    public init(_ summary: MobileStoreSummary) {
        self.init(id: summary.id, storeCode: summary.storeCode, name: summary.name, city: summary.city, address: summary.address,
                  street: summary.street, zipCode: summary.zipCode, country: summary.country,
                  latitude: summary.latitude, longitude: summary.longitude)
    }

    public var mobile: MobileStoreSummary {
        MobileStoreSummary(id: id, storeCode: storeCode, name: name, city: city, address: address, street: street,
                           zipCode: zipCode, country: country, latitude: latitude, longitude: longitude)
    }
}
