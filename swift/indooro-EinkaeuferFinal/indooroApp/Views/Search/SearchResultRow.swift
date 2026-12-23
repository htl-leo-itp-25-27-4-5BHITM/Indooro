import IndooroModels
import SwiftUI

/// One hit: a tap shows it on the map, the control at the side plans it.
struct SearchResultRow: View {
    let product: Product
    let shelfText: String?
    /// Open quantity on the selected list; 0 if not planned.
    let quantity: Int
    let onShow: () -> Void
    let onAdd: () -> Void
    let onRemoveOne: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        layout {
            Button(action: onShow) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(product.name)
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.ink)
                    Text(shelfText ?? String(localized: "ohne Standort im Markt"))
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.secondaryText)
                    Text(PriceText.format(product.price))
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.ink)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Theme.Spacing.medium)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Zeigt das Produkt auf der Karte")

            if quantity == 0 {
                round("plus", label: "Einplanen", action: onAdd)
            } else {
                HStack(spacing: 0) {
                    round("minus", label: "Eins weniger", action: onRemoveOne)
                    Text(verbatim: "\(quantity)")
                        .font(Theme.Fonts.row.monospacedDigit())
                        .foregroundStyle(Theme.Colors.ink)
                        .frame(minWidth: 24)
                        .accessibilityLabel("Auf der Liste: \(quantity)")
                    round("plus", label: "Noch eins", action: onAdd)
                }
            }
        }
        .screenRow(separator: true)
    }

    private func round(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.Colors.brandText)
                .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                .background(Theme.Colors.brandTint, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .accessibilityHint(product.name)
    }
}
