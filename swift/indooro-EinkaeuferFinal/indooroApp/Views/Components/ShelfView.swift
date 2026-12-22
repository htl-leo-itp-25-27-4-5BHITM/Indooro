import IndooroModels
import SwiftUI

/// One fixture on the floor as a solid block. Titles are drawn by `MapZoneLabelLayer`, so they keep their
/// size while zooming; this view has no text.
struct ShelfView: View {
    let element: LayoutElement
    let pixelsPerMeter: Double
    var zoomScale: Double = 1
    /// Target shelf or shelf of the active stop.
    var isHighlighted = false

    var body: some View {
        let width = CGFloat((element.width ?? 1.0) * pixelsPerMeter)
        let height = CGFloat((element.height ?? 1.0) * pixelsPerMeter)
        let zoom = CGFloat(max(zoomScale, 0.01))
        let isEntrance = element.type == "entrance"
        let style = Theme.ShelfHue(category: element.category).style
        let shape = RoundedRectangle(
            cornerRadius: min(Theme.Radius.shelf / zoom, min(width, height) * 0.3), style: .continuous
        )

        shape
            .fill(isEntrance ? Theme.Colors.brandTint : style.fill)
            .opacity(element.isEmptyMapZone ? 0.4 : 1)
            .overlay(shape.strokeBorder(isEntrance ? Theme.Colors.brandText : style.stroke, lineWidth: 1 / zoom))
            .overlay {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: (Theme.Radius.shelf + 2) / zoom, style: .continuous)
                        .stroke(Theme.Colors.brandText, lineWidth: 3 / zoom)
                        .padding(-2 / zoom)
                }
            }
            .frame(width: width, height: height)
            .rotationEffect(.degrees(element.rotation ?? 0))
            .position(
                x: CGFloat(element.x * pixelsPerMeter) + width / 2,
                y: CGFloat(element.y * pixelsPerMeter) + height / 2
            )
    }
}

extension LayoutElement {
    var displayMapTitle: String? {
        if let label {
            let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, trimmed.localizedCaseInsensitiveCompare("Leer") != .orderedSame {
                return trimmed
            }
        }

        guard let categoryBase else { return nil }
        let formatted = LayoutElement.formattedCategoryTitle(from: categoryBase)
        // „310“ is a category code, not a name for shoppers.
        return formatted == "Regal" || formatted.allSatisfy(\.isNumber) ? nil : formatted
    }

    var isEmptyMapZone: Bool {
        guard let label else { return false }
        return label.trimmingCharacters(in: .whitespacesAndNewlines)
            .localizedCaseInsensitiveCompare("Leer") == .orderedSame
    }

    private static func formattedCategoryTitle(from rawValue: String) -> String {
        let cleaned = rawValue
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let lowercase = cleaned.lowercased()
        if lowercase.isEmpty || lowercase == "undefined" {
            return "Regal"
        }

        switch lowercase {
        case "obst gemuese":
            return "Obst und Gemüse"
        case "molkereiprodukte":
            return "Molkereiprodukte"
        case "tiefkuehlprodukte":
            return "Tiefkühlprodukte"
        case "alkoholfreie getraenke":
            return "Alkoholfreie Getränke"
        default:
            return cleaned
                .split(separator: " ")
                .map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
                .joined(separator: " ")
        }
    }
}
