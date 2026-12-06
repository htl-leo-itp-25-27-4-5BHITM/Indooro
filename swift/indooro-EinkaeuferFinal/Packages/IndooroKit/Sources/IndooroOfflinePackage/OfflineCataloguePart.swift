import Foundation

public struct OfflineProduct: Equatable, Hashable, Sendable {
    public let id: Int
    public let name: String
    /// `nil` when the server has no price (EP-41 decision 6).
    public let price: Double?
    public let layoutCode: String

    public init(id: Int, name: String, price: Double?, layoutCode: String) {
        self.id = id
        self.name = name
        self.price = price
        self.layoutCode = layoutCode
    }
}

/// Decodes one element, `nil` when it has the wrong shape (the element is then counted and dropped).
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

private struct RawProduct: Decodable {
    let id: Int?
    let name: String?
    let price: Double?
    let layoutCode: String?

    private enum CodingKeys: String, CodingKey { case id, name, price, layoutCode }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try? c.decode(Int.self, forKey: .id)
        name = try? c.decode(String.self, forKey: .name)
        price = try? c.decode(Double.self, forKey: .price)
        layoutCode = try? c.decode(String.self, forKey: .layoutCode)
    }
}

private struct RawCatalogue: Decodable {
    let storeCode: String?
    let truncated: Bool
    let products: [Lossy<RawProduct>]

    private enum CodingKeys: String, CodingKey { case storeCode, truncated, products }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        storeCode = try? c.decode(String.self, forKey: .storeCode)
        truncated = (try? c.decode(Bool.self, forKey: .truncated)) ?? false
        products = try c.decode([Lossy<RawProduct>].self, forKey: .products)
    }
}

public struct OfflineCataloguePart: Equatable, Sendable {
    public let storeCode: String?
    public let truncated: Bool
    public let products: [OfflineProduct]
    /// Entries dropped because of a missing or blank name or layout code, or an id that is not an integer.
    public let skippedCount: Int
    /// Kept products whose price is `null`.
    public let withoutPriceCount: Int

    public static func decode(_ data: Data) throws -> OfflineCataloguePart {
        let raw = try JSONDecoder().decode(RawCatalogue.self, from: data)
        var products: [OfflineProduct] = []
        var skipped = 0
        for element in raw.products {
            guard let p = element.value, let id = p.id,
                  let name = p.name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let code = p.layoutCode, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                skipped += 1
                continue
            }
            products.append(OfflineProduct(id: id, name: name, price: p.price, layoutCode: code))
        }
        return OfflineCataloguePart(storeCode: raw.storeCode, truncated: raw.truncated, products: products,
                                    skippedCount: skipped, withoutPriceCount: products.filter { $0.price == nil }.count)
    }
}

public struct OfflineBeaconEntry: Decodable, Equatable, Sendable {
    public let beaconCode: String
    /// Lowercase 32-character hexadecimal UUID without hyphens (OpenAPI `OfflineBeaconEntry`).
    public let uuid: String
    public let major: Int?
    public let minor: Int?
}

public struct OfflineBeaconsPart: Decodable, Equatable, Sendable {
    public let beacons: [OfflineBeaconEntry]

    public static func decode(_ data: Data) throws -> OfflineBeaconsPart {
        try JSONDecoder().decode(OfflineBeaconsPart.self, from: data)
    }
}
