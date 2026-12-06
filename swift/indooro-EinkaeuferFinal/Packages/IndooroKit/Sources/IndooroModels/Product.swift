//
//  Product.swift
//  indooroApp
//
//  Created by Erik Bergmair on 07.02.26.
//

import Foundation

public struct Product: Codable, Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public let price: Double
    public let layoutCode: String // z.B. "310/1/1/1"
    /// EP-44: `nil` = available (field absent, unknown or wrongly typed on the wire).
    public let availability: ProductAvailability?
    public let availabilityReason: ProductUnavailableReason?

    public init(
        id: Int,
        name: String,
        price: Double,
        layoutCode: String,
        availability: ProductAvailability? = nil,
        availabilityReason: ProductUnavailableReason? = nil
    ) {
        self.id = id
        self.name = name
        self.price = price
        self.layoutCode = layoutCode
        self.availability = availability
        self.availabilityReason = availabilityReason
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, price, layoutCode, availability, availabilityReason
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        price = try container.decode(Double.self, forKey: .price)
        layoutCode = try container.decode(String.self, forKey: .layoutCode)
        // A broken availability value must never make the whole product undecodable (lossy arrays would drop it).
        let rawAvailability = (try? container.decodeIfPresent(String.self, forKey: .availability)) ?? nil
        let rawReason = (try? container.decodeIfPresent(String.self, forKey: .availabilityReason)) ?? nil
        availability = rawAvailability.flatMap(ProductAvailability.init(wire:))
        availabilityReason = rawReason.flatMap(ProductUnavailableReason.init(wire:))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(price, forKey: .price)
        try container.encode(layoutCode, forKey: .layoutCode)
        try container.encodeIfPresent(availability?.wireValue, forKey: .availability)
        try container.encodeIfPresent(availabilityReason?.wireValue, forKey: .availabilityReason)
    }
}
