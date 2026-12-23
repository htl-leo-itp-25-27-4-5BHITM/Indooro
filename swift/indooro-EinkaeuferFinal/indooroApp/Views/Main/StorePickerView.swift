import IndooroModels
import SwiftUI

/// „Wo kaufst du ein?“: the first screen without a store, and the way to change it. Whether it shows is decided by
/// `AppRouter.isStorePickerPresented`; this view only calls intents.
struct StorePickerView: View {
    @Environment(AppModel.self) private var model
    @ObservedObject var storeContext: StoreContext
    @State private var query = ""

    private static let searchThreshold = 6

    private var matches: [MobileStoreSummary] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard storeContext.stores.count >= Self.searchThreshold, !term.isEmpty else { return storeContext.stores }
        return storeContext.stores.filter { "\($0.name) \($0.displaySubtitle)".localizedStandardContains(term) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                content
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.margin)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.immediately)
        .background(Theme.Colors.page)
        .task { await storeContext.refreshStores() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            // Only for a change of store: without a store there is nothing to go back to.
            if storeContext.activeStore != nil {
                HStack {
                    Spacer()
                    Button { model.cancelStorePicker() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                            .contentShape(Rectangle())
                    }
                    .disabled(storeContext.loadingStore != nil)
                    .accessibilityLabel("Schließen")
                }
                .padding(.trailing, -Theme.Spacing.medium)
            }
            Text("Wo kaufst du ein?")
                .font(Theme.Fonts.screenTitle)
                .foregroundStyle(Theme.Colors.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, storeContext.activeStore == nil ? Theme.Spacing.large * 2 : 0)
            Text("Dein Markt bestimmt Sortiment, Karte und Weg.")
                .font(.body)
                .foregroundStyle(Theme.Colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, Theme.Spacing.margin)
    }

    @ViewBuilder
    private var content: some View {
        if storeContext.stores.isEmpty {
            emptyContent
        } else {
            if let message = storeContext.listErrorMessage {
                failure(message) { Task { await storeContext.refreshStores() } }
                keepCurrentStore
            }
            storeList
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        switch storeContext.listState {
        case .idle, .loading:
            HStack(spacing: Theme.Spacing.medium) {
                ProgressView()
                Text("Märkte werden geladen …")
                    .foregroundStyle(Theme.Colors.secondaryText)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight)
        case .failed(let message):
            // A failed selection from before the list was there (restore at launch) is named first.
            if case .failed(let store, let selectionMessage) = storeContext.selection {
                failure("\(store.name): \(selectionMessage)") { model.selectStore(store) }
            }
            failure(String(localized: "Märkte konnten nicht geladen werden. \(message)")) { Task { await storeContext.refreshStores() } }
            keepCurrentStore
        case .loaded:
            Text("Noch kein Markt verfügbar.")
                .font(Theme.Fonts.row)
                .foregroundStyle(Theme.Colors.ink)
            Button("Erneut versuchen") { Task { await storeContext.refreshStores() } }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Theme.Spacing.large)
        }
    }

    /// Offline while changing store: the shopper goes on with the current one.
    @ViewBuilder
    private var keepCurrentStore: some View {
        if let store = storeContext.activeStore {
            Button("Weiter mit \(store.name)") { model.cancelStorePicker() }
                .buttonStyle(SecondaryButtonStyle())
                .padding(.bottom, Theme.Spacing.large)
        }
    }

    @ViewBuilder
    private var storeList: some View {
        if storeContext.stores.count >= Self.searchThreshold {
            HStack(spacing: Theme.Spacing.medium) {
                Image(systemName: "magnifyingglass")
                    .accessibilityHidden(true)
                TextField("Markt oder Ort suchen", text: $query)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
            }
            .foregroundStyle(Theme.Colors.secondaryText)
            .padding(.horizontal, Theme.Spacing.large)
            .frame(minHeight: Theme.minimumHitSize)
            .background(Theme.Colors.mapSurround, in: RoundedRectangle(cornerRadius: Theme.Spacing.medium, style: .continuous))
            .padding(.bottom, Theme.Spacing.large)
        }

        Text(matches.count == 1 ? "1 Markt" : "\(matches.count) Märkte")
            .font(Theme.Fonts.secondary.weight(.semibold))
            .foregroundStyle(Theme.Colors.secondaryText)
            .padding(.bottom, Theme.Spacing.small)

        ForEach(matches) { store in
            row(store)
            if case .failed(let failed, let message) = storeContext.selection, failed.id == store.id {
                failure(message) { model.selectStore(store) }
            }
            Theme.Colors.separator.frame(height: 1)
        }
    }

    private func row(_ store: MobileStoreSummary) -> some View {
        Button { model.selectStore(store) } label: {
            HStack(spacing: Theme.Spacing.large) {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(Theme.Colors.brandText)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.name)
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.ink)
                    Text(store.displaySubtitle)
                        .font(Theme.Fonts.secondary)
                        .foregroundStyle(Theme.Colors.secondaryText)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if store.id == storeContext.activeStore?.id {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.Colors.brandText)
                        .accessibilityLabel("Aktueller Markt")
                }
                if storeContext.loadingStore?.id == store.id {
                    ProgressView()
                        .accessibilityLabel("Markt wird geladen")
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.Colors.controlOutline)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, Theme.Spacing.medium)
            .frame(minHeight: Theme.minimumHitSize)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("storeCard-\(store.storeCode)")
    }

    private func failure(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(message, systemImage: "wifi.exclamationmark")
                .font(Theme.Fonts.secondary)
                .foregroundStyle(Color.a11yWarningText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Erneut versuchen", action: retry)
                .font(Theme.Fonts.row)
                .foregroundStyle(Theme.Colors.brandText)
                .frame(minHeight: Theme.minimumHitSize)
        }
        .padding(.vertical, Theme.Spacing.small)
        .accessibilityIdentifier("storePickerError")
    }
}
