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
            Tab("Einkauf", systemImage: "bag", value: AppSection.shopping) {
                ShoppingListsPage(
                    listManager: listManager,
                    sessionManager: sessionManager,
                    storeContext: storeContext,
                    pendingImportPackage: $router.pendingShoppingImportPackage,
                    importErrorMessage: $router.shoppingImportErrorMessage
                )
                .safeAreaInset(edge: .top) { storeSwitcherRow }
            }

            Tab("Suchen", systemImage: "magnifyingglass", value: AppSection.search) {
                ProductsPage(listManager: listManager, storeContext: storeContext, productSearch: model.planningSearch)
                    .safeAreaInset(edge: .top) { storeSwitcherRow }
            }

            if AppEnvironment.allowsExtendedFeatures {
                Tab("Rezepte", systemImage: "fork.knife", value: AppSection.recipes) {
                    RecipesPage(recipeStore: model.recipeStore, listManager: listManager, storeContext: storeContext)
                }
            }

            Tab("Karte", systemImage: "map", value: AppSection.map) {
                StoreMapPage(model: model)
                    .safeAreaInset(edge: .top) {
                        VStack(spacing: 0) {
                            PermissionBanner(manager: beaconManager)
                            ProductSearchFeedback(store: model.mapSearch)
                        }
                    }
                    .safeAreaInset(edge: .bottom) { studyControls }
                    // A running tour takes the whole screen; „Mehr“ leads to list and search.
                    .toolbarVisibility(sessionManager.isActive ? .hidden : .automatic, for: .tabBar)
            }
        }
        // Untere Tab-Leiste auch auf dem iPad (die Tab-API zeigt dort sonst eine obere Leiste).
        .tabViewStyle(.tabBarOnly)
        .environment(model)
        .environment(router)
        .preferredColorScheme(UITestSupport.colorScheme)
        .overlay { launchCover }
        .modifier(StoreSuggestionAlert(model: model, beaconManager: beaconManager, isActive: !router.isStorePickerPresented))
        // The picker is left by choosing or by its close button, both intents of `AppModel`.
        .fullScreenCover(
            isPresented: Binding(get: { router.isStorePickerPresented }, set: { _ in }),
            onDismiss: { showsIntroduction = !introductionCompleted }
        ) {
            StorePickerView(storeContext: storeContext)
                .modifier(StoreSuggestionAlert(model: model, beaconManager: beaconManager, isActive: true))
                .environment(model)
                .preferredColorScheme(UITestSupport.colorScheme)
                .tint(Theme.Colors.brandText)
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
            model.start()
            showsIntroduction = !introductionCompleted && !router.isStorePickerPresented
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

    private var storeSwitcherRow: some View {
        StoreSwitcher(storeContext: storeContext)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.margin)
            .background(Theme.Colors.page)
    }

    /// Calm cover while the last store is restored, so that neither the empty app nor the picker flashes.
    @ViewBuilder
    private var launchCover: some View {
        if storeContext.activeStore == nil && (storeContext.loadingStore != nil || !model.hasStarted) {
            ZStack {
                Theme.Colors.page.ignoresSafeArea()
                if let store = storeContext.loadingStore {
                    VStack(spacing: Theme.Spacing.medium) {
                        ProgressView()
                        Text("\(store.name) wird geöffnet …")
                            .font(Theme.Fonts.secondary)
                            .foregroundStyle(Theme.Colors.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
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

/// Beacon detection suggests a store. Attached to the screen that is on top.
private struct StoreSuggestionAlert: ViewModifier {
    let model: AppModel
    @ObservedObject var beaconManager: BeaconManager
    let isActive: Bool

    func body(content: Content) -> some View {
        content.alert("Filiale erkannt: \(beaconManager.suggestedStore?.name ?? "") – öffnen?", isPresented: Binding(
            get: { isActive && beaconManager.suggestedStore != nil },
            set: { if !$0 && isActive { beaconManager.dismissSuggestedStore() } }
        )) {
            Button("Öffnen") { model.openSuggestedStore() }
            Button("Abbrechen", role: .cancel) { beaconManager.dismissSuggestedStore() }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView(model: AppModel(dependencies: .preview))
    }
}
