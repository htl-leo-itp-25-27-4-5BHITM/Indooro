import SwiftUI

struct PilotIntroduction: View {
    let onContinue: () -> Void
    var body: some View {
        // Scrollable so large Dynamic Type sizes and small iPhones never clip the text or the button.
        ScrollView {
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value24px) {
                Text("Willkommen bei Indooro").font(Theme.Fonts.screenTitle)
                    .foregroundStyle(Theme.Colors.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                IntroductionRow(text: "Plane deine Liste: Unter „Suchen“ findest du Produkte und fügst sie hinzu.", symbol: "list.bullet")
                IntroductionRow(text: "Tippe auf „Einkauf starten“ und geh Stopp für Stopp durch den Markt.", symbol: "map")
                IntroductionRow(text: "Ortung ist freiwillig. Du kannst auch ohne Standort- oder Bluetooth-Zugriff einkaufen.", symbol: "location.slash")
                Button("Los geht's", action: onContinue)
                    .buttonStyle(PrimaryButtonStyle())
            }
            .font(.body)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(IndooroTokens.Spacing.value28px)
        }
        .background(Theme.Colors.page)
        .scrollBounceBehavior(.basedOnSize)
        .interactiveDismissDisabled()
    }
}

/// Icon and wrapping text in one row; a plain `Label` truncated its title at large Dynamic Type sizes.
private struct IntroductionRow: View {
    let text: LocalizedStringKey
    let symbol: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: IndooroTokens.Spacing.value12px))
            : AnyLayout(HStackLayout(alignment: .top, spacing: IndooroTokens.Spacing.value12px))
        layout {
            Image(systemName: symbol)
                .foregroundStyle(Theme.Colors.brandText)
                .accessibilityHidden(true)
            Text(text)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
