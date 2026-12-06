import Foundation

public struct OfflineSearchResult: Equatable, Sendable {
    public let products: [OfflineProduct]
    /// Matching products left out because the server has no price for them (the app model needs one).
    public let excludedWithoutPrice: Int
}

/// Pure, deterministic search over the stored catalogue (design D8). Simpler than the server search:
/// no synonyms, no typo tolerance, no relevance scoring of the server.
public struct OfflineCatalogueSearch: Sendable {
    public static let defaultLimit = 50

    private struct Entry: Sendable {
        let product: OfflineProduct
        let normalizedName: String
        let words: [String]
    }

    private let entries: [Entry]

    public init(products: [OfflineProduct]) {
        entries = products.map {
            let normalized = Self.normalize($0.name)
            return Entry(product: $0, normalizedName: normalized, words: Self.tokens(normalized))
        }
    }

    /// Lower case, diacritics removed, `ß` as `ss`, everything that is not a letter or digit becomes a space.
    static func normalize(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.lowercased().replacingOccurrences(of: "ß", with: "ss").decomposedStringWithCanonicalMapping.unicodeScalars {
            if scalar.properties.generalCategory == .nonspacingMark { continue }
            if CharacterSet.alphanumerics.contains(scalar) { result.append(scalar) } else { result.append(" ") }
        }
        return String(result)
    }

    static func tokens(_ normalized: String) -> [String] {
        normalized.split(whereSeparator: { $0 == " " }).map(String.init)
    }

    public func search(query: String, limit: Int = OfflineCatalogueSearch.defaultLimit) -> OfflineSearchResult {
        let queryTokens = Self.tokens(Self.normalize(query))
        guard !queryTokens.isEmpty, limit > 0 else { return OfflineSearchResult(products: [], excludedWithoutPrice: 0) }

        var ranked: [(tier: Int, entry: Entry)] = []
        var excluded = 0
        for entry in entries {
            let matches = queryTokens.allSatisfy { token in
                entry.words.contains { $0.hasPrefix(token) } || (token.count >= 3 && entry.normalizedName.contains(token))
            }
            guard matches else { continue }
            if entry.product.price == nil { excluded += 1; continue }
            let wholeWords = queryTokens.allSatisfy { entry.words.contains($0) }
            let tier = wholeWords ? 0 : (entry.normalizedName.hasPrefix(queryTokens[0]) ? 1 : 2)
            ranked.append((tier, entry))
        }
        ranked.sort { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            return Self.areInOrder(lhs.entry, rhs.entry)
        }
        return OfflineSearchResult(products: ranked.prefix(limit).map(\.entry.product), excludedWithoutPrice: excluded)
    }

    /// Products whose layout code equals a prefix or starts with `prefix + "/"`, ordered by id.
    public func products(withLayoutCodePrefixes prefixes: [String]) -> OfflineSearchResult {
        var found: [Entry] = []
        var excluded = 0
        for entry in entries {
            let code = entry.product.layoutCode
            guard prefixes.contains(where: { code == $0 || code.hasPrefix($0 + "/") }) else { continue }
            if entry.product.price == nil { excluded += 1 } else { found.append(entry) }
        }
        found.sort { ($0.product.id, $0.product.layoutCode) < ($1.product.id, $1.product.layoutCode) }
        return OfflineSearchResult(products: found.map(\.product), excludedWithoutPrice: excluded)
    }

    /// Total order: normalised name, name, id, layout code.
    private static func areInOrder(_ a: Entry, _ b: Entry) -> Bool {
        if a.normalizedName != b.normalizedName { return a.normalizedName < b.normalizedName }
        if a.product.name != b.product.name { return a.product.name < b.product.name }
        if a.product.id != b.product.id { return a.product.id < b.product.id }
        return a.product.layoutCode < b.product.layoutCode
    }
}
