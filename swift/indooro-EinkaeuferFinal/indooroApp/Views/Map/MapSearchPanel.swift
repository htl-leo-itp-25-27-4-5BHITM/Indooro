import IndooroModels
import SwiftUI

/// Product search over the map: field and results. `onClose` also runs after a result was chosen.
struct MapSearchPanel: View {
    let model: AppModel
    @ObservedObject var search: ProductSearchStore
    @ObservedObject var listManager: ShoppingListManager
    let floor: StoreFloor
    let onClose: () -> Void

    @State private var text = ""
    @State private var rowsHeight: CGFloat = 0
    @FocusState private var isFocused: Bool

    private var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: Theme.Spacing.small) {
            field
            if !search.searchResults.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(search.searchResults, id: \.self) { product in
                            row(product)
                            if product != search.searchResults.last { Divider().overlay(Theme.Colors.separator) }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.large)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: rowsHeight)
                .floatingControlSurface(cornerRadius: Theme.Radius.button)
            } else if query.count > 2 {
                HStack(spacing: Theme.Spacing.medium) {
                    if search.isSearching { ProgressView() }
                    Text(search.isSearching ? "Produkte werden gesucht …" : "Keine Produkte gefunden")
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.secondaryText)
                    Spacer(minLength: 0)
                }
                .padding(Theme.Spacing.large)
                .floatingControlSurface(cornerRadius: Theme.Radius.button)
            }
        }
        .onAppear {
            search.clearSearch()
            isFocused = true
        }
        .onDisappear { search.clearSearch() }
        .onChange(of: query) { _, query in
            if query.count > 2 { search.searchProducts(query: query) } else { search.clearSearch() }
        }
    }

    private var field: some View {
        HStack(spacing: Theme.Spacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Colors.secondaryText)
                .accessibilityHidden(true)
            TextField("Produkt suchen", text: $text,
                      prompt: Text("Produkt suchen").foregroundColor(Theme.Colors.secondaryText))
                .focused($isFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .frame(minHeight: 48)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Suche schließen")
        }
        .padding(.leading, Theme.Spacing.large)
        .padding(.trailing, 2)
        .floatingControlSurface(cornerRadius: 24)
    }

    private func row(_ product: Product) -> some View {
        let isInList = listManager.containsProduct(product)
        let area = floor.shelf(forLayoutCode: product.layoutCode)?.productArea
        return HStack(spacing: Theme.Spacing.medium) {
            Button {
                model.show(product: product)
                onClose()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(product.name)
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.ink)
                    Text([area, PriceText.format(product.price)].compactMap(\.self).joined(separator: ", "))
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.secondaryText)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Auf der Karte anzeigen")

            Button {
                model.add(product: product)
            } label: {
                Image(systemName: isInList ? "checkmark" : "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.Colors.brandText)
                    .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                    .background(Theme.Colors.brandTint, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isInList ? "Noch eins" : "Einplanen")
            .accessibilityHint("\(product.name) zur Einkaufsliste hinzufügen")
        }
        .padding(.vertical, 4)
    }
}
