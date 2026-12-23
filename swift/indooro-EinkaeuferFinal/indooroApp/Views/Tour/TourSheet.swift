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

    /// The stop the sheet accepts taps for; `.some(nil)` is the finished state.
    @State private var settledStopID: String??
    @State private var showsUnresolved = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        MapSheet(maxHeight: maxHeight, subject: snapshot.currentStop?.id) {
            if let stop = lastLeftStop { undoBar(stop) }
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
        .task(id: snapshot.currentStop?.id) {
            showsUnresolved = false
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { settledStopID = .some(snapshot.currentStop?.id) }
        }
    }

    /// Every button of the sheet goes through here. When the stop changes, new buttons appear under the finger, so
    /// they ignore taps for 0.7 s; a touch that began on an old button names the old stop (`ifStill:`).
    private func settled(_ action: @escaping () -> Void) -> () -> Void {
        { if settledStopID == .some(snapshot.currentStop?.id) { action() } }
    }

    // MARK: Stop

    @ViewBuilder private func stopContent(_ stop: ShoppingStop) -> some View {
        if let progress = snapshot.tourProgress {
            VStack(alignment: .leading, spacing: Theme.Spacing.medium) {
                // Finished stops are filled, the current one half, so „Stopp 1 von 1“ does not look finished.
                HStack(spacing: 6) {
                    ForEach(1...max(1, progress.stopCount), id: \.self) { number in
                        Capsule()
                            .fill(number < progress.stopNumber ? Theme.Colors.route : Theme.Colors.separator)
                            .overlay(alignment: .leading) {
                                if number == progress.stopNumber {
                                    GeometryReader { Capsule().fill(Theme.Colors.route).frame(width: $0.size.width / 2) }
                                }
                            }
                            .frame(height: 6)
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
                TourItemRow(model: model, item: item, settled: settled)
                if item.id != rows.last?.id { Divider().overlay(Theme.Colors.separator) }
            }
        }

        let unresolved = openWithoutStop
        if !unresolved.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button { showsUnresolved.toggle() } label: {
                    HStack(spacing: Theme.Spacing.small) {
                        Text(snapshot.unresolvedItems.isEmpty
                             ? "\(unresolved.count) Artikel nicht verfügbar"
                             : "\(unresolved.count) Artikel ohne Standort im Markt")
                            .multilineTextAlignment(.leading)
                        Image(systemName: showsUnresolved ? "chevron.up" : "chevron.down")
                            .accessibilityHidden(true)
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.Colors.secondaryText)
                }
                .buttonStyle(QuietButtonStyle())
                .accessibilityValue(showsUnresolved ? Text("Ausgeklappt") : Text("Eingeklappt"))
                .accessibilityIdentifier("tourUnresolved")
                if showsUnresolved {
                    ForEach(unresolved) { item in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.quantity > 1 ? "\(item.name), \(item.quantity) Stück" : item.name)
                                .foregroundStyle(Theme.Colors.ink)
                            if let notice = ShoppingItemNotice.text(for: item) {
                                Text(notice).foregroundStyle(Theme.Colors.secondaryText)
                            }
                        }
                        .font(Theme.Fonts.secondary)
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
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
                Button(action: settled { model.completeCurrentStop(ifStill: stop.id) }) {
                    Label("Alles gefunden", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryButtonStyle())
                moreMenu(stop)
            }
        }
    }

    private func moreMenu(_ stop: ShoppingStop) -> some View {
        Menu {
            Button(action: settled { model.skipCurrentStop(ifStill: stop.id) }) {
                Label("Stopp überspringen", systemImage: "forward.end")
            }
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
            let large = dynamicTypeSize.isAccessibilitySize
            let layout = large
                ? AnyLayout(VStackLayout(spacing: Theme.Spacing.small))
                : AnyLayout(HStackLayout(spacing: Theme.Spacing.medium))
            layout {
                Button("Ja, erledigt", action: settled { model.confirmArrival(ifStill: stop.id) })
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("arrivalSuggestionYes")
                HStack(spacing: Theme.Spacing.medium) {
                    Button("Noch nicht", action: settled { model.rejectArrival() })
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("arrivalSuggestionNo")
                    moreMenu(stop)
                }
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
            String(localized: "\(items.map(\.name).formatted(.list(type: .and))): nicht gefunden")
        } else {
            String(localized: "\(area) abgehakt")
        }
        // Stacked at accessibility sizes, so „Rückgängig“ is not broken apart.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.medium))
        return layout {
            Text(text)
                .font(Theme.Fonts.secondary)
                .foregroundStyle(Theme.Colors.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Rückgängig", action: settled { model.undoLastStopCompletion() })
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.brandText)
                .buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, Theme.Spacing.large)
        .padding(.top, dynamicTypeSize.isAccessibilitySize ? Theme.Spacing.small : 0)
        .background(Theme.Colors.brandTint, in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
        .accessibilityIdentifier("undoBar")
    }

    // MARK: Finished

    /// Open items that are no stop: no shelf in this store, or reported unavailable.
    private var openWithoutStop: [ShoppingListItem] { snapshot.unresolvedItems + snapshot.unavailableItems }

    /// The same with the ticked ones, so that a tick can be taken back.
    private var looseItems: [ShoppingListItem] {
        (openWithoutStop + snapshot.completedItems.filter {
            floor.shelf(forLayoutCode: $0.layoutCode) == nil || $0.availability == .unavailable
        })
            .sorted { $0.effectiveSortOrder < $1.effectiveSortOrder }
    }

    private var finishedContent: some View {
        let summary = snapshot.tourSummary
        let onlyWithoutShelf = summary.found + summary.notFound + summary.skipped == 0 && !openWithoutStop.isEmpty
        let rows: [(String, Int)] = [
            (String(localized: "Gefunden"), summary.found),
            (String(localized: "Nicht gefunden"), summary.notFound),
            (String(localized: "Übersprungen"), summary.skipped),
        ].filter { $0.1 > 0 }
        let loose = looseItems
        let looseTitle: LocalizedStringKey = loose.allSatisfy { $0.availability == .unavailable }
            ? "Nicht verfügbar" : "Ohne Standort im Markt"
        return VStack(alignment: .leading, spacing: Theme.Spacing.large) {
            Text(onlyWithoutShelf
                 ? (snapshot.unresolvedItems.isEmpty ? "Nicht verfügbar" : "Kein Standort im Markt")
                 : "Geschafft")
                .font(Theme.Fonts.sheetTitle)
                .foregroundStyle(Theme.Colors.ink)
                .accessibilityAddTraits(.isHeader)
            if !rows.isEmpty {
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
            if !loose.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(looseTitle)
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Frag dafür das Personal.")
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.secondaryText)
                    ForEach(loose) { item in
                        TourItemRow(model: model, item: item, offersNotFound: false, settled: settled)
                        if item.id != loose.last?.id { Divider().overlay(Theme.Colors.separator) }
                    }
                }
            }
        }
    }

    private var finishedActions: some View {
        VStack(spacing: Theme.Spacing.small) {
            Button("Einkauf abschließen", action: settled {
                model.stopTour()
                model.router.open(.shopping)
            })
            .buttonStyle(PrimaryButtonStyle())
            Button("Liste ansehen", action: settled { model.router.open(.shopping) })
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.brandText)
                .buttonStyle(QuietButtonStyle())
        }
    }
}

/// One item of the stop. The whole row ticks it; „Nicht gefunden“ takes it out of the tour.
private struct TourItemRow: View {
    let model: AppModel
    let item: ShoppingListItem
    var offersNotFound = true
    let settled: (@escaping () -> Void) -> () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        layout {
            Button(action: settled { model.toggleItem(item) }) {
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
                            .fixedSize(horizontal: false, vertical: true)
                        if let notice = ShoppingItemNotice.text(for: item) {
                            Text(notice)
                                .font(.footnote)
                                .foregroundStyle(Theme.Colors.secondaryText)
                        }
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
            .accessibilityValue([item.status.badgeTitle, ShoppingItemNotice.text(for: item)].compactMap(\.self).joined(separator: ", "))
            .accessibilityIdentifier("tourItem")

            if item.status == .open && offersNotFound {
                Button(action: settled { model.markItemNotFound(item) }) {
                    Text("Nicht gefunden")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.Colors.secondaryText)
                        .padding(.horizontal, Theme.Spacing.medium)
                        .padding(.vertical, Theme.Spacing.small)
                        .overlay(Capsule().strokeBorder(Theme.Colors.controlOutline.opacity(0.7), lineWidth: 1))
                }
                    .buttonStyle(QuietButtonStyle())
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
