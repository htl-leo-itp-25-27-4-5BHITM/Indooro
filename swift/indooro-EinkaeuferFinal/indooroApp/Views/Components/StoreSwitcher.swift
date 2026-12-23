import SwiftUI

/// Current store in a screen header; a tap opens the store picker. Shows the offline or substitute-plan notice.
struct StoreSwitcher: View {
    @Environment(AppModel.self) private var model
    @ObservedObject var storeContext: StoreContext

    var body: some View {
        Button { model.openStorePicker() } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Theme.Spacing.small) {
                    Text(storeContext.activeStore?.name ?? String(localized: "Markt wählen"))
                        .font(Theme.Fonts.row)
                        .foregroundStyle(Theme.Colors.brandText)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.Colors.controlOutline)
                        .accessibilityHidden(true)
                }
                if let notice = storeContext.layoutNotice {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.secondaryText)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Markt wechseln")
        .accessibilityIdentifier("storeSwitcher")
    }
}
