import IndooroModels
import SwiftUI

/// A category of the active store, taken from the shelves of its floor plan. The mobile API has no category list.
struct SearchCategory: Equatable, Identifiable {
    let name: String
    /// `layoutCode` prefixes of the shelves with this name, for example „520/1“.
    let layoutCodes: [String]

    var id: String { name }

    static func inStore(_ elements: [LayoutElement]) -> [SearchCategory] {
        var codes: [String: Set<String>] = [:]
        for element in elements where element.type == "shelf" {
            let name = element.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty, let code = element.category, !code.isEmpty else { continue }
            codes[name, default: []].insert(code)
        }
        return codes
            .map { SearchCategory(name: $0.key, layoutCodes: $0.value.sorted()) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// Filter „Kennzeichnung“ of a category. The mobile API has no such field, so the product name decides.
enum ProductLabel: CaseIterable, Identifiable {
    case all, bio, demeter

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .all: "Alle"
        case .bio: "Bio"
        case .demeter: "Demeter"
        }
    }

    func matches(_ productName: String) -> Bool {
        switch self {
        case .all: true
        case .bio: productName.localizedStandardContains("bio")
        case .demeter: productName.localizedStandardContains("demeter")
        }
    }
}
