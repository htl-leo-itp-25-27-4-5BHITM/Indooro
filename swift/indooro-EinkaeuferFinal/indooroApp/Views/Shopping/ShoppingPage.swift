import IndooroModels
import IndooroNavigation
import SwiftUI

/// Tab „Einkauf“: the selected list, its open and finished items and the one button into the store.
struct ShoppingPage: View {
    @ObservedObject var listManager: ShoppingListManager
    @ObservedObject var sessionManager: ShoppingSessionManager
    @ObservedObject var storeContext: StoreContext

    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @State private var dialog = ShoppingListDialog()

    private var list: ShoppingList? { listManager.selectedList }
    private var isOnTour: Bool { list != nil && list?.id == sessionManager.activeListID }

    var body: some View {
        let open = list.map { listManager.openItems(in: $0.id) } ?? []
        let finished = (list?.items ?? []).filter { $0.status.isCompleted }.sorted { $0.updatedAt > $1.updatedAt }
        // The same resolution the tour is planned from: one stop per shelf, items without a shelf are no stop.
        let resolved = list.map {
            ShoppingStopResolver.resolve(
                for: $0, layoutElements: storeContext.floor.elements, storeCode: storeContext.activeStoreCode
            )
        }

        List {
            header(openCount: open.count, stopCount: resolved?.stops.count ?? 0, finishedCount: finished.count)

            if open.isEmpty && finished.isEmpty {
                Text("Deine Liste ist leer. Suche die Artikel, die du heute brauchst.")
                    .font(.body)
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .screenRow(vertical: Theme.Spacing.large)
            } else {
                Button { router.open(.search) } label: {
                    Label("Artikel hinzufügen", systemImage: "plus")
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.brandText)
                        .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .screenRow(separator: true)
            }

            ForEach(open) { row($0) }

            if !finished.isEmpty {
                RowGroupTitle(text: String(localized: "Erledigt"))
                ForEach(finished) { row($0) }
            }
        }
        .tabScreen(storeContext: storeContext)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Without a floor plan nothing is known about places; starting then leads to the store picker.
            let nothingHere = !open.isEmpty && resolved?.stops.isEmpty == true && !storeContext.floor.elements.isEmpty
            dock(hasOpenItems: !open.isEmpty, nothingHere: nothingHere && !isOnTour)
        }
        .modifier(ShoppingListDialogs(listManager: listManager, dialog: $dialog))
        .onAppear { listOpened() }
        .onChange(of: list?.id) { listOpened() }
        .onChange(of: open.compactMap(\.productID)) { preloadSuggestions() }
        .onChange(of: storeContext.activeStore?.id) { preloadSuggestions() }
    }

    private func header(openCount: Int, stopCount: Int, finishedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            HStack(alignment: .top, spacing: Theme.Spacing.small) {
                ScreenTitle(text: list?.name ?? String(localized: "Einkauf"))
                if let list {
                    ShoppingListMenu(
                        listManager: listManager, list: list, isOnTour: isOnTour,
                        openCount: openCount, finishedCount: finishedCount, dialog: $dialog
                    )
                }
            }
            if openCount > 0 || finishedCount > 0 {
                Text(summary(openCount: openCount, stopCount: stopCount))
                    .font(.body)
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("listSummary")
            }
        }
        .screenRow(vertical: Theme.Spacing.small)
    }

    private func summary(openCount: Int, stopCount: Int) -> String {
        guard openCount > 0 else {
            let left = list?.items.filter { $0.status == .missing || $0.status == .skipped }.count ?? 0
            return left == 0 ? String(localized: "Alles erledigt") : String(localized: "\(left) Artikel nicht gekauft")
        }
        let items = String(localized: "\(openCount) Artikel offen")
        guard stopCount > 0 else { return items }
        let stops = stopCount == 1 ? String(localized: "1 Stopp") : String(localized: "\(stopCount) Stopps")
        return String(localized: "\(items), \(stops) im Markt")
    }

    private func row(_ stored: ShoppingListItem) -> some View {
        let item = stored.seen(inStore: storeContext.activeStoreCode)
        return ShoppingItemRow(
            item: item,
            shelfText: storeContext.floor.location(ofLayoutCode: item.layoutCode),
            hasFloor: !storeContext.floor.elements.isEmpty,
            onToggle: { model.toggleItem(item, in: list?.id) },
            onQuantity: { quantity in
                if let list { listManager.updateItemQuantity(item.id, in: list.id, quantity: quantity) }
            }
        )
    }

    private func dock(hasOpenItems: Bool, nothingHere: Bool) -> some View {
        VStack(spacing: Theme.Spacing.small) {
            if nothingHere {
                Text("Keiner deiner Artikel hat einen Standort in diesem Markt.")
                    .font(Theme.Fonts.secondary)
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let list, isOnTour || hasOpenItems {
                Button(isOnTour ? "Einkauf fortsetzen" : "Einkauf starten") { model.startTour(listID: list.id) }
                    .disabled(nothingHere)
            } else {
                Button("Artikel suchen") { router.open(.search) }
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.top, Theme.Spacing.medium)
        .padding(.bottom, Theme.Spacing.large)
        .background(Theme.Colors.page)
    }

    private func listOpened() {
        if let list { model.listOpened(list.id) }
        preloadSuggestions()
    }

    private func preloadSuggestions() {
        if let list { model.preloadSuggestions(for: list) }
    }
}
