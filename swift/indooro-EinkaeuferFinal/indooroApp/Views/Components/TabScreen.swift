import SwiftUI

extension View {
    /// Plain list of a tab: page colour, pinned store switcher as the page header, no navigation bar.
    func tabScreen(storeContext: StoreContext) -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.Colors.page)
            .environment(\.defaultMinListRowHeight, Theme.minimumHitSize)
            .safeAreaInset(edge: .top, spacing: 0) {
                StoreSwitcher(storeContext: storeContext)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Theme.Spacing.margin)
                    .background(Theme.Colors.page)
            }
    }

    /// Row on the page: 20 pt side margins, no card. A separator spans the content width below the row.
    func screenRow(separator: Bool = false, vertical: CGFloat = 0) -> some View {
        listRowInsets(EdgeInsets(top: vertical, leading: Theme.Spacing.margin, bottom: vertical, trailing: Theme.Spacing.margin))
            .listRowBackground(Theme.Colors.page)
            .listRowSeparator(.hidden, edges: .top)
            .listRowSeparator(separator ? .visible : .hidden, edges: .bottom)
            .listRowSeparatorTint(Theme.Colors.separator)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}

/// Screen title in the content, below the store switcher.
struct ScreenTitle: View {
    let text: String

    var body: some View {
        // One line, a step smaller if needed, before a word is hyphenated.
        ViewThatFits(in: .horizontal) {
            Text(text).font(Theme.Fonts.screenTitle).lineLimit(1)
            Text(text).font(.title.bold()).lineLimit(1)
            Text(text).font(Theme.Fonts.screenTitle).fixedSize(horizontal: false, vertical: true)
        }
            .foregroundStyle(Theme.Colors.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Quiet heading of a group of rows.
struct RowGroupTitle: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.Fonts.secondary.weight(.semibold))
            .foregroundStyle(Theme.Colors.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .screenRow(vertical: Theme.Spacing.small)
            .padding(.top, Theme.Spacing.large)
    }
}
