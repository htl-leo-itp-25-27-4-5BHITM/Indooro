import IndooroNavigation
import SwiftUI

/// Renders one `GuidanceBannerState` (change add-ios-guidance-banner-ui, design D3).
/// Draws no background: the page supplies the surface. Not yet built on macOS (unverified).
struct GuidanceBannerView: View {
    let state: GuidanceBannerState

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        content
            .padding(.horizontal, IndooroTokens.Spacing.value14px)
            .padding(.vertical, IndooroTokens.Spacing.value10px)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.accessibilityLabel)
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier(GuidanceBannerState.accessibilityIdentifier)
    }

    @ViewBuilder
    private var content: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                symbol
                texts
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: IndooroTokens.Spacing.value10px) {
                symbol
                texts
                Spacer(minLength: 0)
            }
        }
    }

    private var symbol: some View {
        Image(systemName: state.symbol.rawValue)
            .font(.headline)
            .foregroundStyle(state.isApproximate ? Color.a11yWarningText : Color.primary)
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value2px) {
            Text(state.primaryText)
                .font(.headline)
                .fontWeight(state.isImminent ? .bold : .semibold)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            if let secondary = state.secondaryText {
                Text(secondary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview("Turn with detail") {
    GuidanceBannerView(state: GuidanceBannerState(
        symbol: .turnRight, primaryText: "In 12 Meter rechts abbiegen", secondaryText: "Entlang „Backmittel“",
        accessibilityLabel: "In 12 Meter rechts abbiegen. Entlang „Backmittel“.", isApproximate: false, isImminent: false
    ))
}
