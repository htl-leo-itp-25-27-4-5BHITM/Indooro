import IndooroModels
import SwiftUI

/// Tabs, sheets and alerts of the app. The stores and everything that connects them live in `AppModel`.
struct ContentView: View {
    let model: AppModel

    @ObservedObject private var storeContext: StoreContext
    @ObservedObject private var beaconManager: BeaconManager
    @ObservedObject private var listManager: ShoppingListManager
    @ObservedObject private var sessionManager: ShoppingSessionManager
    @ObservedObject private var studyStore: StudySessionStore

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppEnvironment.profileOverrideKey) private var profileOverride = ""
    @AppStorage("IndooroIntroductionCompleted") private var introductionCompleted = false
    @State private var showsIntroduction = false

    init(model: AppModel) {
        self.model = model
        storeContext = model.storeContext
        beaconManager = model.beaconManager
        listManager = model.listManager
        sessionManager = model.sessionManager
        studyStore = model.studyStore
    }

    var body: some View {
        @Bindable var router = model.router
        TabView(selection: $router.selectedSection) {
            Tab("Start", systemImage: "house.fill", value: AppSection.start) {
                HomeDashboardView(selectedList: listManager.selectedList, activeBanner: sessionManager.banner())
            }

            Tab("Planung", systemImage: "plus.circle.fill", value: AppSection.planning) {
                ProductsPage(listManager: listManager, storeContext: storeContext, productSearch: model.planningSearch)
            }

            if AppEnvironment.allowsExtendedFeatures {
                Tab("Rezepte", systemImage: "fork.knife", value: AppSection.recipes) {
                    RecipesPage(recipeStore: model.recipeStore, listManager: listManager, storeContext: storeContext)
                }
            }

            Tab("Einkaufen", systemImage: "checklist.checked", value: AppSection.shopping) {
                ShoppingListsPage(
                    listManager: listManager,
                    sessionManager: sessionManager,
                    storeContext: storeContext,
                    pendingImportPackage: $router.pendingShoppingImportPackage,
                    importErrorMessage: $router.shoppingImportErrorMessage
                )
            }

            Tab("Karte", systemImage: "map.fill", value: AppSection.map) {
                StoreMapPage(model: model)
                    .safeAreaInset(edge: .top) {
                        VStack(spacing: 0) {
                            PermissionBanner(manager: beaconManager)
                            ProductSearchFeedback(store: model.mapSearch)
                        }
                    }
                    .safeAreaInset(edge: .bottom) { studyControls }
            }
        }
        // Untere Tab-Leiste auch auf dem iPad (die Tab-API zeigt dort sonst eine obere Leiste).
        .tabViewStyle(.tabBarOnly)
        .environment(model)
        .environment(router)
        .preferredColorScheme(UITestSupport.colorScheme)
        .alert("Filiale erkannt: \(beaconManager.suggestedStore?.name ?? "") – öffnen?", isPresented: Binding(
            get: { beaconManager.suggestedStore != nil },
            set: { if !$0 { beaconManager.dismissSuggestedStore() } }
        )) {
            Button("Öffnen") { model.openSuggestedStore() }
            Button("Abbrechen", role: .cancel) { beaconManager.dismissSuggestedStore() }
        }
        .onReceive(NotificationCenter.default.publisher(for: StudySessionStore.openRequested)) { _ in
            guard AppEnvironment.isStudyModeEnabled else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { router.isStudySessionPresented = true }
        }
        .sheet(isPresented: $router.isStudySessionPresented) { StudySessionView(model: model) }
        .sheet(isPresented: $showsIntroduction) {
            PilotIntroduction { introductionCompleted = true; showsIntroduction = false }
        }
        .onAppear {
            showsIntroduction = !introductionCompleted
            model.start()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await model.saveNow() } }
        }
        .onChange(of: profileOverride) { _, _ in model.featureProfileChanged() }
        .onOpenURL { model.receiveShoppingTransfer($0) }
        .sheet(item: suggestionBinding) { prompt in
            UpsellPromptSheet(
                prompt: prompt,
                onAddSuggestion: { model.acceptSuggestion($0, prompt: prompt) },
                onDismiss: { model.upsellModel.dismissCurrentPrompt() },
                onSuppressProduct: { model.upsellModel.dismissCurrentPrompt(suppressProduct: true) }
            )
            .presentationDetents([.height(360), .medium, .large])
            .presentationDragIndicator(.visible)
        }
        // Last, so that sheets and alerts above inherit the app colour instead of system blue.
        .tint(Color(red: 0.12, green: 0.46, blue: 0.39))
    }

    @ViewBuilder
    private var studyControls: some View {
        if AppEnvironment.isStudyModeEnabled && studyStore.session != nil {
            VStack {
                if studyStore.running?.task.condition == .app { StudyRunningControls(store: studyStore) }
                Button("Testleitung") { model.router.isStudySessionPresented = true }
            }
            .padding(.horizontal)
            .background(.regularMaterial)
        }
    }

    private var suggestionBinding: Binding<UpsellPrompt?> {
        Binding(
            get: { AppEnvironment.allowsExtendedFeatures ? model.upsellModel.activePrompt : nil },
            set: { if $0 == nil { model.upsellModel.clearPrompt(reason: "sheet_binding_nil") } }
        )
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView(model: AppModel(dependencies: .preview))
    }
}
