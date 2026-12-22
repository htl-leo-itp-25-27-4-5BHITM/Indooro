import Foundation
import IndooroModels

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
