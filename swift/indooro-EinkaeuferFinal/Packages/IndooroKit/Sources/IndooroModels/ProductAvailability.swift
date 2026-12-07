import Foundation

/// Availability of a product as the backend reports it (EP-44, `GET /products/by-ids`).
/// `nil` on a product or item means "available"; unknown wire values map to `nil`.
public enum ProductAvailability: String, Codable, Sendable {
    case available
    case unavailable
    case relocated

    /// Maps the upper-case wire value (`AVAILABLE`, `UNAVAILABLE`, `RELOCATED`); anything else gives `nil`.
    public init?(wire: String) {
        switch wire {
        case "AVAILABLE": self = .available
        case "UNAVAILABLE": self = .unavailable
        case "RELOCATED": self = .relocated
        default: return nil
        }
    }

    public var wireValue: String { rawValue.uppercased() }
}

public enum ProductUnavailableReason: String, Codable, Sendable {
    case outOfStock
    case discontinued

    /// Maps the wire value (`OUT_OF_STOCK`, `DISCONTINUED`); anything else gives `nil`.
    public init?(wire: String) {
        switch wire {
        case "OUT_OF_STOCK": self = .outOfStock
        case "DISCONTINUED": self = .discontinued
        default: return nil
        }
    }

    public var wireValue: String {
        switch self {
        case .outOfStock: return "OUT_OF_STOCK"
        case .discontinued: return "DISCONTINUED"
        }
    }
}
