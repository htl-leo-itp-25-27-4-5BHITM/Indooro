import IndooroModels
import SwiftUI

/// The running tour: current stop with its items, or the finished state. Values come from the parent, every change
/// goes through an intent of `AppModel`.
struct TourSheet: View {
    let model: AppModel
    let snapshot: ShoppingRouteSnapshot
    let floor: StoreFloor
    let distance: String?
    let arrivalSuggestion: ArrivalSuggestion?
    let lastLeftStop: LeftStop?
    let maxHeight: CGFloat

    /// The stop whose „Rückgängig“ bar timed out.
    @State private var expiredUndo: LeftStop?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        MapSheet(maxHeight: maxHeight) {
            if let stop = lastLeftStop, stop != expiredUndo { undoBar(stop) }
            if let stop = snapshot.currentStop {
                stopContent(stop)
            } else {
                finishedContent
            }
        } actions: {
            if let stop = snapshot.currentStop {
                stopActions(stop)
            } else {
                finishedActions
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Einkaufstour")
        .accessibilityIdentifier("tourPanel")
        .task(id: lastLeftStop) {
            expiredUndo = nil
            // VoiceOver users need more than five seconds, so their bar stays until the next stop.
            guard let stop = lastLeftStop, !UIAccessibility.isVoiceOverRunning else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { expiredUndo = stop }
        }
    }

    // MARK: Stop

    @ViewBuilder private func stopContent(_ stop: ShoppingStop) -> some View {
        if let progress = snapshot.tourProgress {
            VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                HStack(spacing: 6) {
                    ForEach(1...max(1, progress.stopCount), id: \.self) { number in
                        Capsule()
                            .fill(number <= progress.stopNumber ? Theme.Colors.route : Theme.Colors.separator)
                            .frame(height: 5)
                    }
                }
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
                    layout {
                        Text(progress.text)
                            .font(Theme.Fonts.secondary.weight(.semibold))
                            .foregroundStyle(Theme.Colors.route)
                        if let distance {
                            Text(distance)
                                .font(Theme.Fonts.secondary)
                                .foregroundStyle(Theme.Colors.secondaryText)
                                .accessibilityIdentifier("tourDistance")
                        }
                    }
                    Text(floor.area(of: stop))
                        .font(Theme.Fonts.sheetTitle)
                        .foregroundStyle(Theme.Colors.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("tourStopTitle")
                    if let aisle = floor.elements.first(where: { $0.id == stop.shelfID })?.areaAndAisle?.aisle {
                        Text(aisle)
                            .font(Theme.Fonts.secondary)
                            .foregroundStyle(Theme.Colors.secondaryText)
                    }
                }
            }
        }

        let rows = itemRows(of: stop)
        VStack(spacing: 0) {
            ForEach(rows) { item in
                TourItemRow(model: model, item: item)
                if item.id != rows.last?.id { Divider().overlay(Theme.Colors.separator) }
            }
        }

        if snapshot.unresolvedProductCount > 0 {
            Text("\(snapshot.unresolvedProductCount) Artikel ohne Standort im Markt")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.secondaryText)
        }
    }

    /// Open items of the stop plus the ones of this shelf that are already ticked, in list order.
    private func itemRows(of stop: ShoppingStop) -> [ShoppingListItem] {
        let ticked = snapshot.completedItems.filter { floor.shelf(forLayoutCode: $0.layoutCode)?.id == stop.shelfID }
        return (stop.items + ticked).sorted { $0.effectiveSortOrder < $1.effectiveSortOrder }
    }

    @ViewBuilder private func stopActions(_ stop: ShoppingStop) -> some View {
        if let suggestion = arrivalSuggestion {
            arrivalActions(suggestion, stop: stop)
        } else {
            HStack(spacing: Theme.Spacing.medium) {
                Button {
                    model.completeCurrentStop()
                } label: {
                    Label("Alles gefunden", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryButtonStyle())
                moreMenu
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button { model.skipCurrentStop() } label: { Label("Stopp überspringen", systemImage: "forward.end") }
            Button { model.replan() } label: { Label("Neu planen", systemImage: "arrow.triangle.2.circlepath") }
            Button { model.toggleRouteMode() } label: {
                Label("Reihenfolge: \(snapshot.routeMode.title)", systemImage: "arrow.up.arrow.down")
            }
            Button { model.router.open(.search) } label: { Label("Produkt suchen", systemImage: "magnifyingglass") }
            Button { model.router.open(.shopping) } label: { Label("Liste", systemImage: "list.bullet") }
        } label: {
            Image(systemName: "ellipsis")
                .font(Theme.Fonts.button)
                .foregroundStyle(Theme.Colors.brandText)
                .frame(width: Theme.buttonHeight, height: Theme.buttonHeight)
                .background(Theme.Colors.brandTint,
                            in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
        }
        .accessibilityLabel("Mehr")
        .accessibilityIdentifier("tourMore")
    }

    /// Non-blocking question at the stop: „Ja, erledigt“ does the same as „Alles gefunden“.
    private func arrivalActions(_ suggestion: ArrivalSuggestion, stop: ShoppingStop) -> some View {
        let question = String(localized: "Bist du bei \(floor.area(of: stop))?")
        return VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            Text(question)
                .font(Theme.Fonts.row)
                .foregroundStyle(Theme.Colors.ink)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: Theme.Spacing.medium) {
                Button("Ja, erledigt") { model.confirmArrival() }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("arrivalSuggestionYes")
                Button("Noch nicht") { model.rejectArrival() }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("arrivalSuggestionNo")
                moreMenu
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("arrivalSuggestion")
        .onAppear { AccessibilityNotification.Announcement(question).post() }
    }

    private func undoBar(_ stop: LeftStop) -> some View {
        let items = snapshot.completedItems.filter { stop.itemIDs.contains($0.id) }
        let area = floor.shelf(forLayoutCode: items.compactMap(\.layoutCode).first)?.productArea ?? stop.title
        let text = if items.allSatisfy({ $0.status == .skipped }) {
            String(localized: "\(area) übersprungen")
        } else if items.allSatisfy({ $0.status == .missing }) {
            String(localized: "\(area): nicht gefunden")
        } else {
            String(localized: "\(area) abgehakt")
        }
        return HStack(spacing: Theme.Spacing.medium) {
            Text(text)
                .font(Theme.Fonts.secondary)
                .foregroundStyle(Theme.Colors.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Rückgängig") { model.undoLastStopCompletion() }
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.brandText)
                .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.Spacing.large)
        .background(Theme.Colors.brandTint, in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
        .accessibilityIdentifier("undoBar")
    }

    // MARK: Finished

    private var finishedContent: some View {
        let summary = snapshot.tourSummary
        let rows: [(String, Int)] = [
            (String(localized: "Gefunden"), summary.found),
            (String(localized: "Nicht gefunden"), summary.notFound),
            (String(localized: "Übersprungen"), summary.skipped),
            (String(localized: "Ohne Standort im Markt"), summary.withoutShelf),
        ]
        return VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
            Text("Geschafft")
                .font(Theme.Fonts.sheetTitle)
                .foregroundStyle(Theme.Colors.ink)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(rows, id: \.0) { title, count in
                    HStack {
                        Text(title)
                        Spacer(minLength: Theme.Spacing.medium)
                        Text(verbatim: "\(count)").fontWeight(.semibold).monospacedDigit()
                    }
                    .font(.body)
                    .foregroundStyle(Theme.Colors.ink)
                    .frame(minHeight: Theme.minimumHitSize)
                    .accessibilityElement(children: .combine)
                    if title != rows.last?.0 { Divider().overlay(Theme.Colors.separator) }
                }
            }
        }
    }

    private var finishedActions: some View {
        VStack(spacing: Theme.Spacing.small) {
            Button("Einkauf abschließen") {
                model.stopTour()
                model.router.open(.shopping)
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("Liste ansehen") { model.router.open(.shopping) }
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.brandText)
                .frame(maxWidth: .infinity, minHeight: Theme.minimumHitSize)
                .buttonStyle(.plain)
        }
    }
}

/// One item of the stop. The whole row ticks it; „Nicht gefunden“ takes it out of the tour.
private struct TourItemRow: View {
    let model: AppModel
    let item: ShoppingListItem
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        layout {
            Button {
                model.toggleItem(item)
            } label: {
                HStack(spacing: Theme.Spacing.large) {
                    Image(systemName: symbol)
                        .font(.title2)
                        .foregroundStyle(item.status == .done ? Theme.Colors.brandText : Theme.Colors.controlOutline)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(Theme.Fonts.row)
                            .strikethrough(item.status == .done)
                            .foregroundStyle(item.status == .open ? Theme.Colors.ink : Theme.Colors.secondaryText)
                        if item.status == .missing || item.status == .skipped {
                            Text(item.status.badgeTitle)
                                .font(.footnote)
                                .foregroundStyle(Theme.Colors.secondaryText)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if item.quantity > 1 {
                        Text(verbatim: "\(item.quantity)×")
                            .font(.body)
                            .foregroundStyle(Theme.Colors.secondaryText)
                    }
                }
                .padding(.vertical, 6)
                .frame(minHeight: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.quantity > 1 ? String(localized: "\(item.name), \(item.quantity) Stück") : item.name)
            .accessibilityValue(item.status.badgeTitle)
            .accessibilityIdentifier("tourItem")

            if item.status == .open {
                Button("Nicht gefunden") { model.markItemNotFound(item) }
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.secondaryText)
                    .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize)
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.name) nicht gefunden")
            }
        }
    }

    private var symbol: String {
        switch item.status {
        case .open: "circle"
        case .done: "checkmark.circle.fill"
        case .missing, .skipped: "minus.circle"
        }
    }
}
