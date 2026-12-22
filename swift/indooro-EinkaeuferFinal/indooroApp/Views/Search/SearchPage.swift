import IndooroModels
import SwiftUI

/// Tab „Suchen“: categories of the store before typing, then the hits.
struct SearchPage: View {
    @ObservedObject var listManager: ShoppingListManager
    @ObservedObject var storeContext: StoreContext
    @ObservedObject var productSearch: ProductSearchStore

    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var category: SearchCategory?
    @State private var label = ProductLabel.all
    @FocusState private var isTyping: Bool

    /// The backend answers from three characters on.
    private static let minimumQueryLength = 3

    private var query: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            ScreenTitle(text: String(localized: "Suchen"))
                .screenRow(vertical: Theme.Spacing.small)
            searchField
                .screenRow(vertical: Theme.Spacing.small)

            if !query.isEmpty {
                if query.count < Self.minimumQueryLength {
                    note(String(localized: "Gib mindestens 3 Zeichen ein."))
                } else {
                    results
                }
            } else if let category {
                categoryHeader(category)
                results
            } else {
                categories
            }
        }
        .tabScreen(storeContext: storeContext)
        .scrollDismissesKeyboard(.immediately)
        .onChange(of: text) { _, newValue in
            if !newValue.isEmpty { category = nil }
            runSearch()
        }
        .onChange(of: storeContext.activeStoreCode) {
            text = ""
            category = nil
        }
        .onChange(of: category) { label = .all }
        // A started tour clears the search while the field keeps its text.
        .onAppear {
            if !productSearch.isSearching && !productSearch.hasCompletedSearch && productSearch.errorMessage == nil {
                runSearch()
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.medium) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.Colors.secondaryText)
                .accessibilityHidden(true)
            TextField("Was möchtest du kaufen?", text: $text)
                .focused($isTyping)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { isTyping = false }
                .frame(minHeight: Theme.buttonHeight)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark")
                        .foregroundStyle(Theme.Colors.ink)
                        .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Suche löschen")
            }
        }
        .padding(.leading, Theme.Spacing.large)
        .padding(.trailing, Theme.Spacing.small)
        .background(Theme.Colors.mapSurround, in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
    }

    @ViewBuilder
    private var categories: some View {
        let categories = SearchCategory.inStore(storeContext.floor.elements)
        if categories.isEmpty {
            note(String(localized: "Suche nach einem Produkt, zum Beispiel Milch."))
        } else {
            RowGroupTitle(text: String(localized: "Kategorien"))
            ForEach(categories) { candidate in
                Button {
                    isTyping = false
                    category = candidate
                    productSearch.searchProducts(layoutCodePrefixes: candidate.layoutCodes)
                } label: {
                    HStack {
                        Text(candidate.name)
                            .font(Theme.Fonts.row)
                            .foregroundStyle(Theme.Colors.ink)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.Colors.controlOutline)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, Theme.Spacing.small)
                    .frame(minHeight: Theme.buttonHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .screenRow(separator: true)
            }
        }
    }

    private func categoryHeader(_ category: SearchCategory) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                self.category = nil
                productSearch.clearSearch()
            } label: {
                Label("Alle Kategorien", systemImage: "chevron.left")
                    .font(Theme.Fonts.secondary.weight(.semibold))
                    .foregroundStyle(Theme.Colors.brandText)
                    .frame(minHeight: Theme.minimumHitSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            Text(category.name)
                .font(Theme.Fonts.sheetTitle)
                .foregroundStyle(Theme.Colors.ink)
                .accessibilityAddTraits(.isHeader)
            Picker("Kennzeichnung", selection: $label) {
                ForEach(ProductLabel.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, Theme.Spacing.medium)
        }
        .screenRow(vertical: Theme.Spacing.small)
    }

    @ViewBuilder
    private var results: some View {
        if let error = productSearch.errorMessage {
            VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                Text("Suche nicht möglich")
                    .font(Theme.Fonts.row)
                    .foregroundStyle(Theme.Colors.ink)
                Text(error)
                    .font(Theme.Fonts.secondary)
                    .foregroundStyle(Theme.Colors.secondaryText)
                Button("Erneut versuchen") { productSearch.retry() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .screenRow(vertical: Theme.Spacing.large)
        } else if productSearch.isSearching {
            HStack(spacing: Theme.Spacing.medium) {
                ProgressView()
                Text("Produkte werden gesucht …")
                    .font(Theme.Fonts.secondary)
                    .foregroundStyle(Theme.Colors.secondaryText)
            }
            .screenRow(vertical: Theme.Spacing.large)
        } else if productSearch.hasCompletedSearch {
            // The label filter belongs to category browsing, free-text hits stay complete.
            let products = category == nil
                ? productSearch.searchResults
                : productSearch.searchResults.filter { label.matches($0.name) }
            hits(products.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
        }
    }

    @ViewBuilder
    private func hits(_ products: [Product]) -> some View {
        if products.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                Text(category == nil ? "Keine Treffer für „\(query)“" : "Keine Produkte in diesem Bereich")
                    .font(Theme.Fonts.row)
                    .foregroundStyle(Theme.Colors.ink)
                Text(category == nil ? "Probiere einen anderen Suchbegriff." : "Wähle „Alle“ oder suche oben nach einem Produkt.")
                    .font(Theme.Fonts.secondary)
                    .foregroundStyle(Theme.Colors.secondaryText)
            }
            .screenRow(vertical: Theme.Spacing.large)
        } else {
            RowGroupTitle(text: products.count == 1 ? String(localized: "1 Treffer") : String(localized: "\(products.count) Treffer"))
            ForEach(products, id: \.self) { product in
                let item = listManager.selectedList?.items.first {
                    $0.productID == product.id && $0.layoutCode == product.layoutCode && $0.status == .open
                }
                SearchResultRow(
                    product: product,
                    shelfText: ShelfLocationDescriptor.make(layoutCode: product.layoutCode, shelves: storeContext.floor.elements)?.primary,
                    quantity: item?.quantity ?? 0,
                    onShow: {
                        isTyping = false
                        model.show(product: product)
                    },
                    onAdd: { model.add(product: product) },
                    onRemoveOne: {
                        if let item, let listID = listManager.selectedList?.id {
                            listManager.updateItemQuantity(item.id, in: listID, quantity: item.quantity - 1)
                        }
                    }
                )
            }
        }
    }

    private func note(_ message: String) -> some View {
        Text(message)
            .font(Theme.Fonts.secondary)
            .foregroundStyle(Theme.Colors.secondaryText)
            .screenRow(vertical: Theme.Spacing.large)
    }

    private func runSearch() {
        if query.count >= Self.minimumQueryLength {
            productSearch.searchProducts(query: query, size: 80)
        } else if let category {
            productSearch.searchProducts(layoutCodePrefixes: category.layoutCodes)
        } else {
            productSearch.clearSearch()
        }
    }
}
