import SwiftUI

/// Floating controls at the top of the map.

struct MapRoundButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.Colors.ink)
                .frame(width: 48, height: 48)
                .floatingControlSurface(cornerRadius: 24)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Store name with a chevron; a tap opens the store picker. The name stays a text of its own for VoiceOver.
struct MapStorePill: View {
    let name: String
    let notice: String?
    let action: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .fixedSize(horizontal: false, vertical: true)
                    .font(Theme.Fonts.row)
                    .foregroundStyle(Theme.Colors.ink)
                    .accessibilityAddTraits(.isHeader)
                if let notice {
                    Text(notice)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.secondaryText)
                }
            }
            Image(systemName: "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.Colors.controlOutline)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .floatingControlSurface(cornerRadius: 24)
        .overlay {
            Button(action: action) { Color.clear.contentShape(Capsule()) }
                .buttonStyle(.plain)
                .accessibilityLabel("Markt wechseln")
                .accessibilityIdentifier("storeSwitcher")
        }
    }
}

/// One control for everything about the own position. Its menu offers „Ich bin hier“ and „QR-Code scannen“.
/// The simulated position has no menu and cannot be dismissed.
struct MapPositionChip: View {
    let position: ShopperPosition?
    let isTrusted: Bool
    let statusMessage: String?
    let onSetOnMap: () -> Void
    let onScan: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if position?.source == .simulated {
            Text("Simulierter Standort, keine Messung")
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.simulatedText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.Spacing.large)
                .padding(.vertical, Theme.Spacing.small)
                .frame(minHeight: Theme.minimumHitSize)
                .background(Theme.Colors.simulatedTint, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
                .accessibilityIdentifier("simulatedPositionChip")
        } else {
            Menu {
                Button(action: onSetOnMap) { Label("Ich bin hier", systemImage: "hand.tap") }
                Button(action: onScan) { Label("QR-Code scannen", systemImage: "qrcode.viewfinder") }
            } label: {
                if isTrusted {
                    Image(systemName: "location.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Theme.Colors.brandText)
                        .frame(width: 48, height: 48)
                        .floatingControlSurface(cornerRadius: 24)
                } else {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(spacing: Theme.Spacing.medium))
                    layout {
                        Text(title)
                            .foregroundStyle(Theme.Colors.ink)
                            .multilineTextAlignment(.leading)
                        Text("Festlegen")
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.Colors.brandText)
                            .fixedSize()
                    }
                    .font(Theme.Fonts.secondary)
                    .padding(.horizontal, Theme.Spacing.large)
                    .padding(.vertical, Theme.Spacing.small)
                    .frame(minHeight: Theme.minimumHitSize)
                    .floatingControlSurface(cornerRadius: 22)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isTrusted ? String(localized: "Position festlegen") : String(localized: "\(title), festlegen"))
            .accessibilityIdentifier(isTrusted ? "positionMenu" : "positionBanner")
        }
    }

    private var title: String {
        position == nil ? String(localized: "Standort unbekannt") : statusMessage ?? String(localized: "Standort ungenau")
    }
}

/// What a tap on the map does right now.
struct MapTapHint: View {
    let title: LocalizedStringKey
    var onCancel: (() -> Void)?

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            Text(title)
                .font(Theme.Fonts.secondary.weight(.semibold))
                .foregroundStyle(Theme.Colors.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let onCancel {
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.Colors.secondaryText)
                        .frame(width: Theme.minimumHitSize, height: Theme.minimumHitSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Abbrechen")
            }
        }
        .padding(.leading, Theme.Spacing.large)
        .padding(.trailing, onCancel == nil ? Theme.Spacing.large : 0)
        .frame(minHeight: Theme.minimumHitSize)
        .floatingControlSurface(cornerRadius: 22)
    }
}
