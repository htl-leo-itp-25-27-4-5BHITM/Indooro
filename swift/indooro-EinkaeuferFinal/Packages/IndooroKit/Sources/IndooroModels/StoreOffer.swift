import Foundation

/// Place of an offer in the store (EP-45 `MobilePlacement`). `shelfElementId` is an opaque string.
public struct OfferPlacement: Hashable, Sendable {
    public let layoutCode: String
    public let shelfElementId: String

    public init(layoutCode: String, shelfElementId: String) {
        self.layoutCode = layoutCode
        self.shelfElementId = shelfElementId
    }
}

/// One offer of `GET /mobile/stores/{storeId}/offers`. Text is plain text and must never be rendered as markup.
public struct StoreOffer: Hashable, Sendable, Identifiable {
    public let id: String
    public let productID: Int?
    public let productName: String
    public let regularPrice: Double?
    public let offerPrice: Double
    public let label: String
    /// Last valid day, `YYYY-MM-DD` in the store zone (kept as string, no offset-less `Date` parsing).
    public let validTo: String
    public let placement: OfferPlacement?
    public let routeStop: Bool

    public init(
        id: String,
        productID: Int?,
        productName: String,
        regularPrice: Double?,
        offerPrice: Double,
        label: String,
        validTo: String,
        placement: OfferPlacement?,
        routeStop: Bool
    ) {
        self.id = id
        self.productID = productID
        self.productName = productName
        self.regularPrice = regularPrice
        self.offerPrice = offerPrice
        self.label = label
        self.validTo = validTo
        self.placement = placement
        self.routeStop = routeStop
    }
}

extension StoreOffer: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, productId, productName, regularPrice, offerPrice, label, validTo, placement, routeStop
    }

    private struct PlacementWire: Decodable {
        let layoutCode: String?
        let shelfElementId: OpaqueString?
    }

    /// Strings, and integers as their decimal text (the server sends strings; the type of ids is opaque here).
    private struct OpaqueString: Decodable {
        let value: String?
        init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if let text = try? single.decode(String.self) {
                value = text
            } else if let number = try? single.decode(Int64.self) {
                value = String(number)
            } else {
                value = nil
            }
        }
    }

    /// Throws when the offer is unusable (see `OfferDecodingError`); the response decoder drops such offers.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let id = try c.decodeIfPresent(OpaqueString.self, forKey: .id)?.value, !id.isEmpty else {
            throw OfferDecodingError.unusable("id")
        }
        let name = (try? c.decodeIfPresent(String.self, forKey: .productName)) ?? nil
        let label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? nil
        guard let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OfferDecodingError.unusable("productName")
        }
        guard let label, !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OfferDecodingError.unusable("label")
        }
        guard let validTo = (try? c.decodeIfPresent(String.self, forKey: .validTo)) ?? nil,
              OfferValidity.isRealCalendarDay(validTo) else {
            throw OfferDecodingError.unusable("validTo")
        }
        guard let offerPrice = Self.price(c, .offerPrice), offerPrice.isFinite, offerPrice > 0 else {
            throw OfferDecodingError.unusable("offerPrice")
        }
        var regular = Self.price(c, .regularPrice)
        if let value = regular, !(value.isFinite && value > 0) { regular = nil }

        var placement: OfferPlacement?
        if let wire = (try? c.decodeIfPresent(PlacementWire.self, forKey: .placement)) ?? nil,
           let code = wire.layoutCode, !code.isEmpty,
           let shelf = wire.shelfElementId?.value, !shelf.isEmpty {
            placement = OfferPlacement(layoutCode: code, shelfElementId: shelf)
        }

        self.init(
            id: id,
            productID: (try? c.decodeIfPresent(Int.self, forKey: .productId)) ?? nil,
            productName: name,
            regularPrice: regular,
            offerPrice: offerPrice,
            label: label,
            validTo: validTo,
            placement: placement,
            routeStop: (try? c.decodeIfPresent(Bool.self, forKey: .routeStop)) ?? false
        )
    }

    /// A JSON number, or a decimal string such as "1.79".
    private static func price(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let number = try? c.decodeIfPresent(Double.self, forKey: key) { return number }
        if let text = try? c.decodeIfPresent(String.self, forKey: key) {
            return Double(text.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }
}

public enum OfferDecodingError: Error, Equatable {
    case unusable(String)
}

public struct StoreOffersResponse: Sendable {
    /// At most this many offers are read (the server sends at most 200).
    public static let maxOffers = 200

    public let storeId: String
    /// Store-local day (`Europe/Vienna`) the list is valid for, `YYYY-MM-DD`.
    public let date: String
    public let offers: [StoreOffer]
    /// Number of offers that were dropped as unusable (log the count only, never names).
    public let droppedCount: Int

    public init(storeId: String, date: String, offers: [StoreOffer], droppedCount: Int) {
        self.storeId = storeId
        self.date = date
        self.offers = offers
        self.droppedCount = droppedCount
    }

    public static func decode(from data: Data) throws -> StoreOffersResponse {
        try JSONDecoder().decode(StoreOffersResponse.self, from: data)
    }
}

extension StoreOffersResponse: Decodable {
    private enum CodingKeys: String, CodingKey { case storeId, date, offers }

    private struct Attempt: Decodable {
        let offer: StoreOffer?
        init(from decoder: Decoder) throws { offer = try? StoreOffer(from: decoder) }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let date = try c.decode(String.self, forKey: .date)
        guard OfferValidity.isRealCalendarDay(date) else {
            throw DecodingError.dataCorruptedError(forKey: .date, in: c, debugDescription: "date is not YYYY-MM-DD")
        }
        let attempts = try c.decode([Attempt].self, forKey: .offers).prefix(Self.maxOffers)
        let offers = attempts.compactMap(\.offer)
        self.init(
            storeId: (try? c.decodeIfPresent(String.self, forKey: .storeId)) ?? "",
            date: date,
            offers: offers,
            droppedCount: attempts.count - offers.count
        )
    }
}

/// Calendar-day logic in the store zone. Days are compared as `YYYY-MM-DD` strings.
public enum OfferValidity {
    public static let storeTimeZone: TimeZone = TimeZone(identifier: "Europe/Vienna") ?? TimeZone(secondsFromGMT: 3600)!

    /// `YYYY-MM-DD` that really exists in the proleptic Gregorian calendar.
    public static func isRealCalendarDay(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              text.utf8.allSatisfy({ ($0 >= 48 && $0 <= 57) || $0 == 45 }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), day >= 1 else { return false }
        let leap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
        let lengths = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= lengths[month - 1]
    }

    public static func dayString(of date: Date, timeZone: TimeZone = storeTimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// True when `validTo` (last valid day) is before the current day of `date` in `timeZone`.
    /// An unreadable `validTo` is never reported as ended.
    public static func hasEnded(validTo: String, on date: Date, timeZone: TimeZone = storeTimeZone) -> Bool {
        guard isRealCalendarDay(validTo) else { return false }
        return validTo < dayString(of: date, timeZone: timeZone)
    }
}

/// Offers are time critical: usable only on the response's day and for a few hours.
public enum OfferCachePolicy {
    public static let maxAge: TimeInterval = 6 * 3600

    public static func isUsable(
        responseDate: String,
        fetchedAt: Date,
        now: Date,
        timeZone: TimeZone = OfferValidity.storeTimeZone
    ) -> Bool {
        let age = now.timeIntervalSince(fetchedAt)
        guard age >= -60, age <= maxAge else { return false }
        return responseDate == OfferValidity.dayString(of: now, timeZone: timeZone)
    }
}

/// Throttle of the offer fetch (per store).
public enum OffersSchedule {
    public static let minInterval: TimeInterval = 10 * 60

    public static func shouldFetch(lastFetch: Date?, now: Date) -> Bool {
        guard let lastFetch else { return true }
        let elapsed = now.timeIntervalSince(lastFetch)
        return elapsed < 0 || elapsed >= minInterval
    }
}
