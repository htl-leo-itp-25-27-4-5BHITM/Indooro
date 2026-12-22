import IndooroModels
import SwiftUI

/// What the „Mehr“ menu has open.
struct ShoppingListDialog {
    struct Share: Identifiable {
        let id = UUID()
        let fileURL: URL
        let listID: UUID
        /// Set when the shared quantities leave the list after a completed share.
        let moved: [ShoppingShareSelection]?
    }

    var isCreating = false
    var renaming: ShoppingList?
    var deleting: ShoppingList?
    var clearing: ShoppingList?
    var name = ""
    var isImporting = false
    var selecting: ShoppingList?
    var share: Share?
    var isHelpShown = false
    var isEndingTour = false
}

/// Every list action of the „Einkauf“ tab.
struct ShoppingListMenu: View {
    @ObservedObject var listManager: ShoppingListManager
    let list: ShoppingList
    let isOnTour: Bool
    let openCount: Int
    let finishedCount: Int
    @Binding var dialog: ShoppingListDialog

    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    var body: some View {
        Menu {
            if listManager.lists.count > 1 {
                Section("Liste wechseln") {
                    Picker("Liste wechseln", selection: Binding(get: { list.id }, set: { listManager.selectList($0) })) {
                        ForEach(listManager.lists) { Text($0.name).tag($0.id) }
                    }
                }
            }
            if isOnTour {
                Button { dialog.isEndingTour = true } label: { Label("Einkauf beenden", systemImage: "xmark.circle") }
            }
            Button {
                dialog.name = ""
                dialog.isCreating = true
            } label: { Label("Neue Liste", systemImage: "plus") }
            Button {
                dialog.name = list.name
                dialog.renaming = list
            } label: { Label("Umbenennen", systemImage: "pencil") }
            Button { dialog.isImporting = true } label: { Label("Importieren", systemImage: "square.and.arrow.down") }
            Button { dialog.share(list.id, selections: nil, move: false, from: listManager, router: router) } label: {
                Label("Liste exportieren", systemImage: "square.and.arrow.up")
            }
            if openCount > 0 {
                Button { dialog.selecting = list } label: { Label("Artikel teilen", systemImage: "person.2") }
            }
            if finishedCount > 0 {
                Button(role: .destructive) { dialog.clearing = list } label: {
                    Label("Erledigtes entfernen", systemImage: "trash")
                }
            }
            if listManager.lists.count > 1 {
                Button(role: .destructive) { dialog.deleting = list } label: {
                    Label("Liste löschen", systemImage: "trash")
                }
            }
            Button { dialog.isHelpShown = true } label: { Label("Hilfe", systemImage: "questionmark.circle") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.Colors.ink)
                .frame(minWidth: Theme.minimumHitSize, minHeight: Theme.minimumHitSize, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Mehr")
    }
}

extension ShoppingListDialog {
    /// Writes the transfer file and opens the share sheet.
    mutating func share(
        _ listID: UUID, selections: [ShoppingShareSelection]?, move: Bool,
        from listManager: ShoppingListManager, router: AppRouter
    ) {
        do {
            let package = try listManager.makeTransferPackage(
                for: listID, selections: selections, kind: selections == nil ? .fullList : .itemSelection
            )
            let url = try ShoppingTransferService.writePackageToTemporaryFile(package)
            share = Share(fileURL: url, listID: listID, moved: move ? selections : nil)
        } catch {
            router.shoppingImportErrorMessage = error.localizedDescription
        }
    }
}

/// Alerts, file importer and sheets behind the menu and behind an opened list file.
struct ShoppingListDialogs: ViewModifier {
    @ObservedObject var listManager: ShoppingListManager
    @Binding var dialog: ShoppingListDialog

    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        @Bindable var router = router
        content
            .alert("Neue Liste", isPresented: $dialog.isCreating) {
                TextField("Name", text: $dialog.name)
                Button("Abbrechen", role: .cancel) {}
                Button("Erstellen") { listManager.createList(named: dialog.name) }
            } message: {
                Text("Lege eine weitere Einkaufsliste an.")
            }
            .alert("Liste umbenennen", isPresented: isPresent($dialog.renaming)) {
                TextField("Name", text: $dialog.name)
                Button("Abbrechen", role: .cancel) {}
                Button("Speichern") {
                    if let list = dialog.renaming { listManager.renameList(list.id, to: dialog.name) }
                }
            } message: {
                Text("Passe den Namen der Liste an.")
            }
            .alert("Liste löschen?", isPresented: isPresent($dialog.deleting), presenting: dialog.deleting) { list in
                Button("Löschen", role: .destructive) { model.deleteList(list.id) }
                Button("Abbrechen", role: .cancel) {}
            } message: { list in
                Text("„\(list.name)“ wird mit allen Artikeln gelöscht.")
            }
            .alert("Erledigtes entfernen?", isPresented: isPresent($dialog.clearing), presenting: dialog.clearing) { list in
                Button("Entfernen", role: .destructive) { listManager.clearCompletedItems(in: list.id) }
                Button("Abbrechen", role: .cancel) {}
            } message: { list in
                Text("Erledigte Artikel: \(list.items.count { $0.status.isCompleted }). Sie werden aus der Liste entfernt.")
            }
            .fileImporter(isPresented: $dialog.isImporting, allowedContentTypes: [.indooroShoppingList]) { result in
                do {
                    router.pendingShoppingImportPackage = try ShoppingTransferService.loadPackage(from: result.get())
                    router.shoppingImportErrorMessage = nil
                } catch {
                    router.shoppingImportErrorMessage = error.localizedDescription
                }
            }
            .sheet(item: $router.pendingShoppingImportPackage) { package in
                ShoppingImportPreviewSheet(
                    package: package,
                    availableLists: listManager.lists,
                    preferredMergeTargetID: listManager.selectedList?.id,
                    onImportAsNewList: { name in
                        router.pendingShoppingImportPackage = nil
                        _ = listManager.importPackageAsNewList(package, preferredName: name)
                    },
                    onMergeIntoList: { listID in
                        listManager.mergePackage(package, into: listID)
                        router.pendingShoppingImportPackage = nil
                    }
                )
            }
            .sheet(item: $dialog.selecting) { list in
                ShoppingItemSelectionSheet(
                    list: list,
                    onShareCopy: { dialog.share(list.id, selections: $0, move: false, from: listManager, router: router) },
                    onShareMove: { dialog.share(list.id, selections: $0, move: true, from: listManager, router: router) }
                )
            }
            .sheet(item: $dialog.share) { share in
                ShareSheet(activityItems: [share.fileURL]) { completed in
                    try? FileManager.default.removeItem(at: share.fileURL)
                    dialog.share = nil
                    if completed, let moved = share.moved { listManager.removeSharedSelections(moved, from: share.listID) }
                }
            }
            .modifier(EndTourAlert(isPresented: $dialog.isEndingTour))
            .sheet(isPresented: $dialog.isHelpShown) { PilotIntroduction { dialog.isHelpShown = false } }
            .alert("Aktion fehlgeschlagen", isPresented: isPresent($router.shoppingImportErrorMessage)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(router.shoppingImportErrorMessage ?? "Die Liste konnte nicht importiert werden.")
            }
    }

    private func isPresent<Value>(_ value: Binding<Value?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
