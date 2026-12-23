import SwiftUI
import UIKit

/// The only place where the app maps a semantic role to a value. Values come from the generated
/// `IndooroTokens` and the audited colours in `Color+AccessibilityPalette`.
enum Theme {
    enum Colors {
        private typealias T = IndooroTokens.Color

        /// Brand fill behind white text.
        static let brand = SwiftUI.Color(AccessibilityPalette.brandGreen)
        /// Brand coloured text and icons on light or dark surfaces.
        static let brandText = SwiftUI.Color.a11yBrandGreenText
        static let brandTint = adaptive(T.paletteHexE2efeb, T.paletteHex123a32)
        static let onBrand = T.paletteHexFfffff

        static let ink = adaptive(T.paletteHex11201c, T.paletteHexE7eeeb)
        static let secondaryText = SwiftUI.Color.a11ySecondaryText
        static let page = adaptive(T.paletteHexF7f8f6, T.paletteHex101614)
        static let surface = adaptive(T.paletteHexFfffff, T.paletteHex1b2320)
        static let separator = adaptive(T.paletteHexE1e5e2, T.paletteHex2d3733)
        static let controlOutline = T.paletteHex7a8782

        static let mapSurround = adaptive(T.paletteHexE8ece9, T.paletteHex101614)
        static let mapFloor = surface

        /// Route line and stop markers; white content on top in both appearances.
        static let route = SwiftUI.Color(AccessibilityPalette.routeBlueText)
        /// Marker of a position the shopper set; keeps its value in dark mode because it has a white ring.
        static let markerInk = T.paletteHex11201c
        static let markerRing = T.paletteHexFfffff

        static let simulated = T.paletteHex7a3fb5
        static let simulatedText = adaptive(T.paletteHex5b2a8c, T.paletteHexE0c8f5)
        static let simulatedTint = adaptive(T.paletteHexF1e8fa, T.paletteHex33204a)
    }

    // MARK: Shelf hues

    struct ShelfStyle: Equatable {
        let fill: Color
        /// At least 3:1 against the floor in both appearances.
        let stroke: Color
        let text: Color
    }

    enum ShelfHue: CaseIterable {
        case green, blue, amber, cyan, terracotta, violet, neutral

        /// The one table from category prefix to hue. The layout's `color` is ignored on purpose: the
        /// backend sends the same default for every shelf.
        private static let byCategory: [String: ShelfHue] = [
            "310": .green, "520": .blue, "130": .amber, "540": .amber,
            "530": .cyan, "420": .terracotta, "510": .violet,
        ]

        init(category: String?) {
            let prefix = category?.split(separator: "/").first.map(String.init) ?? ""
            self = Self.byCategory[prefix] ?? .neutral
        }

        var style: ShelfStyle {
            typealias T = IndooroTokens.Color
            // Dark mode swaps fill and text of the same hue.
            func style(_ fill: Color, _ text: Color, _ stroke: Color) -> ShelfStyle {
                ShelfStyle(fill: Colors.adaptive(fill, text), stroke: stroke, text: Colors.adaptive(text, fill))
            }
            switch self {
            case .green: return style(T.paletteHexCfe6c9, T.paletteHex23461f, T.paletteHex4f8a48)
            case .blue: return style(T.paletteHexCadcf3, T.paletteHex1d3c66, T.paletteHex4a78b5)
            case .amber: return style(T.paletteHexF0ddb6, T.paletteHex5a3f0e, T.paletteHex9c741c)
            case .cyan: return style(T.paletteHexC4e4ea, T.paletteHex113f48, T.paletteHex2f8593)
            case .terracotta: return style(T.paletteHexEcd0c5, T.paletteHex5e2a18, T.paletteHexB0644a)
            case .violet: return style(T.paletteHexDbd1ee, T.paletteHex38275f, T.paletteHex7a64b0)
            case .neutral: return style(T.paletteHexE1e5e2, T.paletteHex11201c, T.paletteHex7a8782)
            }
        }
    }

    // MARK: Type, spacing, shape

    enum Fonts {
        static let screenTitle = Font.largeTitle.bold()
        static let sheetTitle = Font.title2.bold()
        static let row = Font.body.weight(.semibold)
        static let secondary = Font.subheadline
        static let button = Font.headline
    }

    enum Spacing {
        static let small = IndooroTokens.Spacing.value8px
        static let medium = IndooroTokens.Spacing.value12px
        static let large = IndooroTokens.Spacing.value16px
        /// Side margin of every screen.
        static let margin = IndooroTokens.Spacing.value20px
    }

    enum Radius {
        static let button = IndooroTokens.Radius.value16px
        static let floor = IndooroTokens.Radius.value16px
        static let shelf = IndooroTokens.Radius.value6px
    }

    static let buttonHeight: CGFloat = 54
    static let minimumHitSize: CGFloat = 44
}

extension Theme.Colors {
    fileprivate static func adaptive(_ light: Color, _ dark: Color) -> Color {
        // @Sendable: SwiftUI resolves colours off the main thread; a main-actor closure traps there.
        Color(UIColor { @Sendable traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light).resolvedColor(with: traits)
        })
    }
}

// MARK: - Controls

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.button)
            .foregroundStyle(Theme.Colors.onBrand)
            .frame(maxWidth: .infinity, minHeight: Theme.buttonHeight)
            .background(Theme.Colors.brand, in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Fonts.button)
            .foregroundStyle(Theme.Colors.brandText)
            .padding(.horizontal, Theme.Spacing.large)
            .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.buttonHeight)
            .background(Theme.Colors.brandTint, in: RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}

extension View {
    /// Surface of a control that floats over the map.
    func floatingControlSurface(cornerRadius: CGFloat = Theme.buttonHeight / 2) -> some View {
        background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
    }
}
