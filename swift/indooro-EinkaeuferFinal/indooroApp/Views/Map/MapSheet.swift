import SwiftUI

/// Bottom sheet of the map: full width, rounded top, scrolls only if its content is higher than `maxHeight`.
/// `actions` stay below the scrolling content, except at accessibility sizes, where everything scrolls.
struct MapSheet<Content: View, Actions: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var contentHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0

    var body: some View {
        let scrollsActions = dynamicTypeSize.isAccessibilitySize
        VStack(spacing: Theme.Spacing.large) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.large) {
                    content
                    if scrollsActions { actions }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(contentHeight, max(88, maxHeight - (scrollsActions ? 0 : actionsHeight))))

            if !scrollsActions {
                actions
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
            }
        }
        .padding(.horizontal, Theme.Spacing.margin)
        .padding(.top, Theme.Spacing.margin)
        .padding(.bottom, Theme.Spacing.medium)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Theme.Colors.surface)
                .shadow(color: .black.opacity(0.12), radius: 12, y: -2)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// Text-only action with a full-size hit area (a frame around a plain button does not grow it).
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}
