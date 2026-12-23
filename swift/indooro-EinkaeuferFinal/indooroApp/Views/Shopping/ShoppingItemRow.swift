import IndooroModels
import SwiftUI

/// One list entry. A tap anywhere toggles it; the quantity has its own menu.
struct ShoppingItemRow: View {
    let item: ShoppingListItem
    /// Shelf of the active store in the shopper's words; `nil` without a matching shelf.
    let shelfText: String?
    /// Without a floor plan nothing is known about locations.
    let hasFloor: Bool
    let onToggle: () -> Void
    let onQuantity: (Int) -> Void

    @ScaledMetric(relativeTo: .body) private var ringSize: CGFloat = 26

    private var isFinished: Bool { item.status.isCompleted }

    private var detail: [String] {
        var lines: [String] = []
        if let shelfText {
            lines.append(shelfText)
        } else if hasFloor {
            lines.append(String(localized: "ohne Standort im Markt"))
        }
        if item.status == .skipped { lines.append(String(localized: "Übersprungen")) }
        if item.status == .missing { lines.append(String(localized: "Nicht gefunden")) }
        if let notice = ShoppingItemNotice.text(for: item) { lines.append(notice) }
        if let recipe = item.recipeSourceText { lines.append(recipe) }
        return lines
    }

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            Button(action: onToggle) {
                HStack(spacing: Theme.Spacing.large) {
                    ring
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(Theme.Fonts.row)
                            .foregroundStyle(isFinished ? Theme.Colors.secondaryText : Theme.Colors.ink)
                            .strikethrough(item.status == .done)
                        ForEach(detail, id: \.self) { line in
                            Text(line)
                                .font(Theme.Fonts.secondary)
                                .foregroundStyle(Theme.Colors.secondaryText)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Theme.Spacing.medium)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(AccessibilityText.shoppingItemValue(isChecked: isFinished))
            .accessibilityHint(isFinished ? "Markiert den Artikel als offen" : "Markiert den Artikel als erledigt")

            Menu { quantityActions } label: {
                HStack(spacing: 4) {
                    Text(verbatim: "\(item.quantity)×").font(.body)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                }
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Menge \(item.quantity) von \(item.name) ändern")
        }
        .contextMenu { quantityActions }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) { onQuantity(0) } label: { Label("Löschen", systemImage: "trash") }
                .tint(.red)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button { onQuantity(item.quantity + 1) } label: { Label("Eins mehr", systemImage: "plus") }
                .tint(Theme.Colors.brand)
        }
        .screenRow(separator: true)
    }

    private var ring: some View {
        ZStack {
            if isFinished {
                Circle().fill(Theme.Colors.brand)
                Image(systemName: item.status == .done ? "checkmark" : "minus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.Colors.onBrand)
            } else {
                Circle().strokeBorder(Theme.Colors.controlOutline, lineWidth: 2)
            }
        }
        .frame(width: ringSize, height: ringSize)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var quantityActions: some View {
        Button { onQuantity(item.quantity + 1) } label: { Label("Eins mehr", systemImage: "plus") }
        if item.quantity > 1 {
            Button { onQuantity(item.quantity - 1) } label: { Label("Eins weniger", systemImage: "minus") }
        }
        Button(role: .destructive) { onQuantity(0) } label: { Label("Löschen", systemImage: "trash") }
    }
}
