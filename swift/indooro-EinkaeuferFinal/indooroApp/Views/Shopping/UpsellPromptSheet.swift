import IndooroModels
import SwiftUI

struct UpsellPromptSheet: View {
    let prompt: UpsellPrompt
    let onAddSuggestion: (UpsellSuggestion) -> Void
    let onDismiss: () -> Void
    let onSuppressProduct: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value6px) {
                        Text("Zu \(prompt.checkedProductName) passt vielleicht noch:")
                            .font(.subheadline)
                            .foregroundStyle(Theme.Colors.secondaryText)
                            .accessibilityAddTraits(.isHeader)

                        ForEach(prompt.suggestions) { suggestion in
                            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
                                HStack(alignment: .firstTextBaseline, spacing: IndooroTokens.Spacing.value10px) {
                                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value3px) {
                                        Text(suggestion.product.name)
                                            .font(.headline)
                                            .lineLimit(2)

                                        Text(suggestion.product.detailText)
                                            .font(.caption)
                                            .foregroundStyle(Theme.Colors.secondaryText)
                                    }

                                    Spacer(minLength: 0)

                                    Button {
                                        onAddSuggestion(suggestion)
                                    } label: {
                                        Label("Hinzufügen", systemImage: "plus.circle.fill")
                                            .labelStyle(.iconOnly)
                                            .font(.title3)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Theme.Colors.brandText)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                                    .accessibilityLabel("\(suggestion.product.name) hinzufügen")
                                    .accessibilityValue(suggestion.reason)
                                    .accessibilityHint("Fügt den Vorschlag der Einkaufsliste hinzu")
                                }

                                Text(suggestion.reason)
                                    .font(.caption)
                                    .foregroundStyle(Theme.Colors.secondaryText)
                                    .lineLimit(3)
                                    .accessibilityHidden(true)
                            }
                            .padding(.vertical, IndooroTokens.Spacing.value5px)
                        }
                    }
                }

                Section {
                    Button("Nein danke") {
                        onDismiss()
                    }
                    .foregroundStyle(.primary)

                    Button("Nicht mehr für dieses Produkt") {
                        onSuppressProduct()
                    }
                    .foregroundStyle(Theme.Colors.secondaryText)
                }
            }
            .navigationTitle("Passt gut dazu")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
