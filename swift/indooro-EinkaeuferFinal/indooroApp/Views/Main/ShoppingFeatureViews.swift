import IndooroModels
import SwiftUI

private func stopCountText(_ count: Int) -> String {
    count == 1 ? "1 Stopp" : "\(count) Stopps"
}

struct ShoppingStopMarker: View {
    let index: Int
    let isActive: Bool

    private var tint: Color {
        isActive ? Color(red: 0.00, green: 0.43, blue: 0.36) : Color(red: 0.15, green: 0.57, blue: 0.88)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(uiColor: .systemBackground))
                .frame(width: isActive ? 34 : 28, height: isActive ? 34 : 28)
                .shadow(color: tint.opacity(0.18), radius: 8, y: 4)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.82)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: isActive ? 26 : 20, height: isActive ? 26 : 20)

            Text("\(index)")
                .font(.caption2.weight(.bold))
                .foregroundColor(.white)
        }
    }
}

struct ShoppingSessionPanel: View {
    let snapshot: ShoppingRouteSnapshot
    /// „Route ab …“ bei Fallback-Ursprung, sonst nil.
    let routeOriginText: String?
    /// Kundensprachlicher Standorttext eines Stopps (Regal des ersten Artikels).
    let locationText: (ShoppingStop) -> String?
    let onOpenList: () -> Void
    let onMarkCurrentStopDone: () -> Void
    let onSkipCurrentStop: () -> Void
    let onToggleMode: () -> Void
    let onReplan: () -> Void

    private let accent = Color(red: 0.00, green: 0.43, blue: 0.36)
    @ScaledMetric(relativeTo: .title) private var arrowIconSize: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value9px) {
            if let currentStop = snapshot.currentStop {
                HStack(alignment: .top, spacing: IndooroTokens.Spacing.value10px) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: arrowIconSize))
                        .foregroundStyle(.white, accent)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value2px) {
                        Text(currentStop.title)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        // The stop title is often the shelf name itself; do not repeat it.
                        if let location = locationText(currentStop), location != currentStop.title {
                            Text(location)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(accent)
                                .lineLimit(2)
                        }

                        Text(currentStop.itemNamesPreview)
                            .font(.caption)
                            .foregroundStyle(Color.a11ySecondaryText)
                            .lineLimit(2)

                        if let routeOriginText {
                            Text(routeOriginText)
                                .font(.caption2)
                                .foregroundStyle(Color.a11ySecondaryText)
                                .lineLimit(2)
                        }
                    }

                    Spacer(minLength: 0)
                }

                // Route controls on their own row so the stop text keeps the full panel width.
                HStack(spacing: IndooroTokens.Spacing.value14px) {
                    Button(snapshot.routeMode.title) {
                        onToggleMode()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())

                    Button("Neu planen") {
                        onReplan()
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())

                    Spacer(minLength: 0)

                    Text("\(stopCountText(snapshot.remainingStopCount)) · \(snapshot.remainingProductCount) offen")
                        .font(.caption2)
                        .foregroundStyle(Color.a11ySecondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                HStack(spacing: IndooroTokens.Spacing.value7px) {
                    Button {
                        onMarkCurrentStopDone()
                    } label: {
                        Text("Erledigt")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.white)
                    .frame(minHeight: 44)
                    .background(accent, in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))

                    Button("Überspringen") {
                        onSkipCurrentStop()
                    }
                    .buttonStyle(.plain)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(accent)
                    .padding(.horizontal, IndooroTokens.Spacing.value8px)
                    .layoutPriority(1)
                    .frame(minHeight: 44)
                    .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))

                    Button {
                        onOpenList()
                    } label: {
                        Image(systemName: "list.bullet")
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))
                    .accessibilityLabel("Einkaufsliste öffnen")
                }
            } else {
                HStack(spacing: IndooroTokens.Spacing.value10px) {
                    Text("Alle Stopps erledigt!")
                        .font(.subheadline)
                        .foregroundStyle(Color.a11ySecondaryText)

                    Spacer()

                    Button("Einkaufen öffnen") {
                        onOpenList()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .controlSize(.small)
                }
            }

            if snapshot.unresolvedProductCount > 0 {
                Label(
                    "\(snapshot.unresolvedProductCount) Artikel ohne Regalposition",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.caption2)
                .foregroundStyle(Color.a11yWarningText)
            }
        }
        .padding(IndooroTokens.Spacing.value12px)
        .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(0.055), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Einkaufstour")
        .accessibilityValue(Text("\(snapshot.remainingStopCount) Stopps, \(snapshot.remainingProductCount) Artikel offen"))
        .accessibilityHint("Zeigt den nächsten Stopp und die Touraktionen")
        .accessibilityIdentifier("tourPanel")
    }
}
