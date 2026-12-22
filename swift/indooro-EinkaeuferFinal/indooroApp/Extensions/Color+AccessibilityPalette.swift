import SwiftUI
import UIKit

extension Color {
    /// Erstellt eine SwiftUI-Farbe aus einer geprüften sRGB-Komponente (siehe AccessibilityPalette).
    init(_ rgb: RGB) {
        self.init(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: 1)
    }

    /// Dunkleres Route-Blau für Text und Füllungen mit weißer Schrift (WCAG AA).
    static var a11yRouteBlueText: Color { Color(AccessibilityPalette.routeBlueText) }

    /// Route text on adaptive surfaces; solid white-on-blue fills keep their audited value.
    static var a11yRouteAccentText: Color {
        adaptiveText(light: Color(AccessibilityPalette.routeBlueText), dark: IndooroTokens.Color.adminLink)
    }

    /// Dunkles Orange für Warnhinweise und Akzenttext auf hellem Hintergrund (WCAG AA).
    static var a11yWarningText: Color {
        adaptiveText(light: Color(AccessibilityPalette.warningText), dark: IndooroTokens.Color.adminWarningText)
    }

    /// Dark green text on pale tinted controls.
    static var a11yBrandGreenText: Color {
        adaptiveText(light: Color(AccessibilityPalette.brandGreenText), dark: IndooroTokens.Color.showcaseAccentStrong)
    }

    /// Secondary text on white and pale card surfaces.
    static var a11ySecondaryText: Color {
        adaptiveText(light: Color(AccessibilityPalette.secondaryText), dark: IndooroTokens.Color.adminTextMuted)
    }

    /// Preserve audited light values while resolving dark text from generated design tokens.
    private static func adaptiveText(light: Color, dark: Color) -> Color {
        // @Sendable: SwiftUI resolves colours off the main thread; a main-actor closure traps there.
        Color(UIColor { @Sendable traits in
            UIColor(traits.userInterfaceStyle == .dark ? dark : light).resolvedColor(with: traits)
        })
    }
}
