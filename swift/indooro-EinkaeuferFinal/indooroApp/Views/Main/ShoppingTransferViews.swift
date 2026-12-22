import IndooroModels
import SwiftUI

struct ShoppingImportPreviewSheet: View {
    let package: ShoppingTransferPackage
    let availableLists: [ShoppingList]
    let preferredMergeTargetID: UUID?
    let onImportAsNewList: (String) -> Void
    let onMergeIntoList: (UUID) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var mergeTargetID: UUID?
    @State private var importedListName = ""

    private var sortedItems: [ShoppingTransferItem] {
        package.items.sorted { lhs, rhs in
            lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Datei") {
                    infoRow(title: "Typ", value: package.kind.title)
                    infoRow(title: "Listenname", value: package.sourceListName)
                    infoRow(title: "Artikel", value: "\(package.totalQuantity)")
                    infoRow(title: "Exportiert", value: package.exportedAt.formatted(date: .abbreviated, time: .shortened))

                    if let sender = package.senderDisplayName, !sender.isEmpty {
                        infoRow(title: "Absender", value: sender)
                    }

                    if let note = package.note, !note.isEmpty {
                        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                            Text("Notiz")
                                .font(.caption)
                                .foregroundStyle(Color.a11ySecondaryText)
                            Text(note)
                                .font(.subheadline)
                        }
                        .padding(.vertical, IndooroTokens.Spacing.value2px)
                    }
                }

                Section("Importieren") {
                    TextField("Name der neuen Liste", text: $importedListName)
                        .textInputAutocapitalization(.words)

                    Button("Neue Liste erstellen und importieren") {
                        onImportAsNewList(normalizedImportedListName)
                    }
                    .buttonStyle(.borderedProminent)

                    if !availableLists.isEmpty {
                        Picker("In Liste zusammenführen", selection: mergeTargetBinding) {
                            ForEach(availableLists) { list in
                                Text(list.name).tag(Optional(list.id))
                            }
                        }

                        Button("In gewählte Liste zusammenführen") {
                            guard let mergeTargetID else { return }
                            onMergeIntoList(mergeTargetID)
                        }
                        .disabled(mergeTargetID == nil)
                    }
                }

                Section("Vorschau") {
                    ForEach(sortedItems.indices, id: \.self) { index in
                        let item = sortedItems[index]
                        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value6px) {
                            HStack(spacing: IndooroTokens.Spacing.value8px) {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                if item.quantity > 1 {
                                    Text("x\(item.quantity)")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, IndooroTokens.Spacing.value6px)
                                        .padding(.vertical, IndooroTokens.Spacing.value2px)
                                        .background(Color.secondary.opacity(0.12), in: Capsule())
                                }
                                Spacer()
                                Text(item.status.badgeTitle)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(item.status == .open ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                            }

                            Text(model.storeContext.floor.location(ofLayoutCode: item.layoutCode) ?? String(localized: "ohne Standort im Markt"))
                                .font(.caption)
                                .foregroundStyle(Color.a11ySecondaryText)
                        }
                        .padding(.vertical, IndooroTokens.Spacing.value2px)
                    }
                }
            }
            .navigationTitle("Liste importieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") {
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            if mergeTargetID == nil {
                mergeTargetID = preferredMergeTargetID ?? availableLists.first?.id
            }
            if importedListName.isEmpty {
                importedListName = package.suggestedImportedListName
            }
        }
    }

    private var normalizedImportedListName: String {
        let trimmed = importedListName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? package.suggestedImportedListName : trimmed
    }

    private var mergeTargetBinding: Binding<UUID?> {
        Binding(
            get: { mergeTargetID },
            set: { mergeTargetID = $0 }
        )
    }

    @ViewBuilder
    private func infoRow(title: String, value: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // Title above value: a narrow value column would break long names letter by letter.
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                Text(title)
                Text(value)
                    .foregroundStyle(Color.a11ySecondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack {
                Text(title)
                Spacer()
                Text(value)
                    .foregroundStyle(Color.a11ySecondaryText)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

struct ShoppingItemSelectionSheet: View {
    let list: ShoppingList
    let onShareCopy: ([ShoppingShareSelection]) -> Void
    let onShareMove: ([ShoppingShareSelection]) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selectedQuantities: [UUID: Int] = [:]

    private var openItems: [ShoppingListItem] {
        list.items
            .filter { $0.status == .open }
            .sorted(by: ShoppingListItem.sortByListOrder)
    }

    private var selectedSelections: [ShoppingShareSelection] {
        openItems.compactMap { item in
            guard let quantity = selectedQuantities[item.id] else {
                return nil
            }

            return ShoppingShareSelection(
                itemID: item.id,
                quantity: min(item.quantity, max(1, quantity))
            )
        }
    }

    private var selectedItemCount: Int {
        selectedSelections.count
    }

    private var selectedQuantityCount: Int {
        selectedSelections.reduce(0) { $0 + $1.quantity }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
                        Text("\(selectedItemCount) von \(openItems.count) Positionen, \(selectedQuantityCount) Artikel ausgewählt")
                            .fixedSize(horizontal: false, vertical: true)
                            .font(.subheadline)
                            .foregroundStyle(Color.a11ySecondaryText)
                        HStack {
                            Button {
                                selectAll()
                            } label: {
                                Text("Alle")
                                    .font(.caption.weight(.semibold))
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)

                            Button {
                                selectedQuantities.removeAll()
                            } label: {
                                Text("Keine")
                                    .font(.caption.weight(.semibold))
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                        }
                        .foregroundStyle(Color.a11yBrandGreenText)
                    }
                }

                Section {
                    ForEach(openItems) { item in
                        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
                            Button {
                                toggle(item)
                            } label: {
                                HStack(alignment: .top, spacing: IndooroTokens.Spacing.value12px) {
                                    Image(systemName: isSelected(item) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(isSelected(item) ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                                        .font(.title3)

                                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                                        HStack(spacing: IndooroTokens.Spacing.value6px) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            if item.quantity > 1 {
                                                Text("x\(item.quantity)")
                                                    .font(.caption2.weight(.bold))
                                                    .padding(.horizontal, IndooroTokens.Spacing.value5px)
                                                    .padding(.vertical, IndooroTokens.Spacing.value2px)
                                                    .background(Color.secondary.opacity(0.12), in: Capsule())
                                                    .foregroundStyle(Color.a11ySecondaryText)
                                            }
                                        }

                                        Text(model.storeContext.floor.location(ofLayoutCode: item.seen(inStore: model.storeContext.activeStoreCode).layoutCode) ?? String(localized: "ohne Standort im Markt"))
                                            .font(.caption)
                                            .foregroundStyle(Color.a11ySecondaryText)

                                        if let note = item.trimmedNote {
                                            Text(note)
                                                .font(.caption)
                                                .foregroundStyle(Color.a11ySecondaryText)
                                                .lineLimit(2)
                                        }
                                    }

                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if isSelected(item), item.quantity > 1 {
                                Stepper(
                                    value: quantityBinding(for: item),
                                    in: 1...item.quantity
                                ) {
                                    Text("Teilen: \(selectedQuantities[item.id] ?? item.quantity) von \(item.quantity)")
                                        .font(.caption)
                                        .foregroundStyle(Color.a11ySecondaryText)
                                }
                            }
                        }
                        .padding(.vertical, IndooroTokens.Spacing.value2px)
                    }
                } header: {
                    Text("Offene Artikel")
                        .font(.headline)
                        .foregroundStyle(Color.a11ySecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .navigationTitle("Artikel teilen")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Text("Abbrechen")
                            .font(.body)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.a11yBrandGreenText)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal)
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: IndooroTokens.Spacing.value10px) {
                    Button("Kopie teilen") {
                        share(using: onShareCopy)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.a11yBrandGreenText)
                    .disabled(selectedSelections.isEmpty)

                    Button {
                        share(using: onShareMove)
                    } label: {
                        Text("Aus Liste senden")
                            .font(.body)
                            .foregroundStyle(Color.a11ySecondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, IndooroTokens.Spacing.value16px)
                            .padding(.vertical, IndooroTokens.Spacing.value8px)
                            .background(Color(uiColor: .systemBackground), in: Capsule())
                            .overlay(Capsule().stroke(Color.a11yBrandGreenText, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(selectedSelections.isEmpty)
                }
                .padding()
                .background(.regularMaterial)
            }
        }
    }

    private func isSelected(_ item: ShoppingListItem) -> Bool {
        selectedQuantities[item.id] != nil
    }

    private func toggle(_ item: ShoppingListItem) {
        if isSelected(item) {
            selectedQuantities[item.id] = nil
        } else {
            selectedQuantities[item.id] = item.quantity
        }
    }

    private func selectAll() {
        selectedQuantities = Dictionary(
            uniqueKeysWithValues: openItems.map { ($0.id, $0.quantity) }
        )
    }

    private func share(using action: @escaping ([ShoppingShareSelection]) -> Void) {
        let selections = selectedSelections
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            action(selections)
        }
    }

    private func quantityBinding(for item: ShoppingListItem) -> Binding<Int> {
        Binding(
            get: { selectedQuantities[item.id] ?? item.quantity },
            set: { newValue in
                selectedQuantities[item.id] = min(item.quantity, max(1, newValue))
            }
        )
    }
}
