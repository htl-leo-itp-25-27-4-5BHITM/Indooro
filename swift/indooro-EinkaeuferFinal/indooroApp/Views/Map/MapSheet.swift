import SwiftUI

/// Bottom sheet of the map: full width, rounded top, scrolls only if its content is higher than `maxHeight`.
/// `actions` stay below the scrolling content at every text size.
struct MapSheet<Content: View, Actions: View>: View {
    let maxHeight: CGFloat
    /// What the sheet is about; when it changes, the content starts at its top again.
    var subject: String?
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    @State private var contentHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0
    @State private var position = ScrollPosition(edge: .top)

    var body: some View {
        VStack(spacing: Theme.Spacing.large) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.large) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollPosition($position)
            .onChange(of: subject) { position.scrollTo(edge: .top) }
            .frame(height: min(contentHeight, max(88, maxHeight - actionsHeight)))

            actions
                // Capped, so the pinned buttons leave room for content and map.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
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
