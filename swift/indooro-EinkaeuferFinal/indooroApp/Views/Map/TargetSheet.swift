import IndooroModels
import SwiftUI

/// One searched product on the map. The route is drawn only after „Weg zeigen“.
struct TargetSheet: View {
    let model: AppModel
    let product: Product
    /// Fixture that carries the product; nil = not on this floor plan.
    let shelf: LayoutElement?
    let distance: String?
    let isRouteShown: Bool
    let isInList: Bool
    let maxHeight: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        MapSheet(maxHeight: maxHeight) {
            HStack(alignment: .top, spacing: Theme.Spacing.medium) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.name)
                        .font(Theme.Fonts.sheetTitle)
                        .foregroundStyle(Theme.Colors.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.body)
                        .foregroundStyle(Theme.Colors.secondaryText)
                    if let detail {
                        Text(detail)
                            .font(Theme.Fonts.secondary)
                            .foregroundStyle(Theme.Colors.secondaryText)
                    }
                    if let distance {
                        Text(distance)
                            .font(Theme.Fonts.secondary.weight(.semibold))
                            .foregroundStyle(Theme.Colors.secondaryText)
                            .accessibilityIdentifier("targetDistance")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    model.clearTarget()
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.Colors.secondaryText)
                        .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ziel entfernen")
            }
        } actions: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Theme.Spacing.medium))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.medium))
            layout {
                if shelf != nil {
                    if isRouteShown {
                        Button {
                            model.stopRoute()
                        } label: {
                            Text("Weg ausblenden")
                                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    } else {
                        Button("Weg zeigen") { model.startRoute(to: product) }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
                Button {
                    model.add(product: product)
                } label: {
                    Label(isInList ? "Auf der Liste" : "Zur Liste", systemImage: isInList ? "checkmark" : "plus")
                        .frame(maxWidth: shelf == nil || dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(isInList)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isRouteShown ? "routePanel" : "productPanel")
    }

    private var subtitle: String {
        let price = product.price > 0 ? PriceText.format(product.price) : nil
        guard let shelf else { return [ShelfLocationDescriptor.notInTestAreaText, price].compactMap(\.self).joined(separator: ", ") }
        return [shelf.areaAndAisle?.area, shelf.areaAndAisle?.aisle, price].compactMap(\.self).joined(separator: ", ")
    }

    /// „2. Boden von unten · Position 3“.
    private var detail: String? {
        ShelfLocationDescriptor.make(layoutCode: product.layoutCode, shelf: shelf)?.detail
    }
}
