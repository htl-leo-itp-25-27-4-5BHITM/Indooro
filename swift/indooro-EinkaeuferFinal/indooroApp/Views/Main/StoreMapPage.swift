import IndooroModels
import SwiftUI
import MapKit

struct StoreMapPage: View {
    @ObservedObject var beaconManager: BeaconManager
    @ObservedObject var navigationSession: NavigationSession
    @ObservedObject var shoppingListManager: ShoppingListManager
    @ObservedObject var shoppingSessionManager: ShoppingSessionManager
    @ObservedObject var productSearch: ProductSearchStore
    var upsellStore: UpsellModel

    @Binding var targetProduct: Product?
    @Binding var pendingLastStoreLayoutOpenRequest: UUID?

    let onNavigateToProduct: (Product) -> Void
    let onAddToList: (Product) -> Void

    @Environment(AppRouter.self) private var router
    @State private var searchText = ""
    @State private var targetGuidance = TargetGuidance()
    @State private var showARRoute = false
    @State private var mapScale: Double = 1.0
    @State private var showSettings = false
    @State private var isShowingStoreOverview = true
    /// Store whose map the shopper opened. Coming back to the "Karte" tab shows that map again,
    /// not the store list; only the back button returns to the list.
    @MainActor private static var openedStoreID: UUID?
    @State private var nextTapSetsPosition = false
    @State private var showAnchorScanner = false
    @State private var anchorScanStatusMessage: String?
    /// Payload eines Scans einer anderen Filiale; solange gesetzt, zeigt ein Alert den Wechsel an.
    @State private var pendingStoreSwitchPayload: AnchorPayload?
    /// Gescannter Anker, der nach dem Store-Wechsel automatisch gesetzt wird.
    @State private var pendingAnchorScan: PendingAnchorScan?
    @State private var pendingStoreSelectionID: UUID?
    /// Heights of the floating controls; the map centres the floor in the area between them.
    @State private var topChromeHeight: CGFloat = 0
    @State private var searchBarHeight: CGFloat = 0
    @State private var bottomPanelHeight: CGFloat = 0
    /// Product panel detent: collapsed peek (name, shelf, route) or expanded details.
    @State private var isProductPanelExpanded = false
    /// The "Tippen setzt Ziel" hint shows for a few seconds after the map opens, then fades.
    @State private var showsTapHint = false
    @State private var tapHintToken = 0
    /// "Ganzen Markt zeigen": request counter and whether the map is zoomed/panned away from the overview.
    @State private var overviewRequest = 0
    @State private var isAwayFromOverview = false
    @MainActor private static var tapHintShown = false
    @State private var storeCameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 48.3069, longitude: 14.2858),
            span: MKCoordinateSpan(latitudeDelta: 0.34, longitudeDelta: 0.48)
        )
    )

    private let accent = Color(red: 0.00, green: 0.43, blue: 0.36)
    private let routeAccent = Color(red: 0.15, green: 0.57, blue: 0.88)
    @ScaledMetric(relativeTo: .title) private var targetIconSize: CGFloat = 34
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var activeShoppingSnapshot: ShoppingRouteSnapshot? {
        shoppingSessionManager.snapshot
    }

    private var activeStore: MobileStoreSummary? {
        beaconManager.activeLayoutStore ?? beaconManager.detectedStore
    }

    /// Offline-Start: die Filialliste ist leer (kein Netz), aber eine Offline-Kopie des Stores ist aktiv.
    /// Dann gibt es in der Filialuebersicht nichts zu waehlen und die Karte wird direkt gezeigt.
    private var hasOfflineStoreLayoutWithoutStoreList: Bool {
        beaconManager.mobileStores.isEmpty && beaconManager.activeLayoutStore != nil
    }

    private var displayUserPosition: CGPoint? {
        beaconManager.userPosition ?? beaconManager.rawUserPosition
    }

    private var showsDebugMapElements: Bool {
        beaconManager.trackingMode == .debugNoBeacons
    }

    private var targetRouteDistanceText: String? {
        guard let meters = activeRouteDistanceMeters else { return nil }
        if meters < 1 {
            return "Noch unter 1 m"
        }
        return "Noch ca. \(Int(meters.rounded())) m"
    }

    /// VoiceOver-Zusammenfassung der Karte: Ziel bzw. aktueller Stopp, Entfernung, Route, Positionsqualität.
    private var mapAccessibilitySummary: String {
        var targetText: String?
        if let target = targetProduct {
            let shelfText = ShelfLocationDescriptor.make(layoutCode: target.layoutCode, shelves: beaconManager.shelves)?.primary
            targetText = AccessibilityText.productRowLabel(name: target.name, shelfText: shelfText)
        } else if let stop = activeShoppingSnapshot?.currentStop {
            targetText = stop.title
        }
        return AccessibilityText.mapSummary(
            targetText: targetText,
            distanceMeters: targetText == nil ? nil : activeRouteDistanceMeters,
            routeOrigin: routeOriginName,
            positionTrusted: beaconManager.isPositionTrusted
        )
    }

    var body: some View {
        ZStack {
            if isShowingStoreOverview {
                storeOverviewView
                    // Map overlay (fixed-width store cards): same accepted cap as the layout overlays.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .transition(.opacity)
            } else {
                indoorLayoutView
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .onAppear {
            if beaconManager.mobileStores.isEmpty {
                beaconManager.refreshMobileStores()
            }
            preloadUpcomingSessionUpsells()
            if openLastStoreLayoutIfRequested() {
                return
            }
            selectOnlyStoreIfOpenRequested()
            // A running shopping tour with a selected store always goes straight to that store's map.
            // Without this, "Tour starten" could land here after the open request was already consumed
            // and fall back to the store list for manually chosen stores.
            let hasActiveTourStore = shoppingSessionManager.activeListID != nil && beaconManager.activeLayoutStore != nil
            withAnimation(.snappy(duration: 0.2)) {
                isShowingStoreOverview = !(beaconManager.isActiveLayoutFromDetectedStore
                    || hasOfflineStoreLayoutWithoutStoreList
                    || hasActiveTourStore
                    || stillShowsOpenedStore)
            }
        }
        .onChange(of: isShowingStoreOverview, initial: false) { _, showsOverview in
            if !showsOverview { Self.openedStoreID = beaconManager.activeLayoutStore?.id }
        }
        .onChange(of: beaconManager.mobileStores, initial: false) { _, _ in
            selectOnlyStoreIfOpenRequested()
            fitStorePins()
        }
        .onChange(of: beaconManager.activeLayoutStore?.id, initial: false) { _, newValue in
            guard newValue != nil else { return }
            let shouldOpenLayout = beaconManager.isActiveLayoutFromDetectedStore
                || pendingStoreSelectionID == newValue
                || hasOfflineStoreLayoutWithoutStoreList
            if shouldOpenLayout {
                pendingStoreSelectionID = nil
                clearSearchAndDismissKeyboard()
                withAnimation(.snappy(duration: 0.28)) {
                    isShowingStoreOverview = false
                }
            }
        }
        .onChange(of: beaconManager.activeLayoutStore?.id, initial: false) { _, _ in
            _ = openLastStoreLayoutIfRequested()
            resolvePendingAnchorScan()
        }
        .onChange(of: beaconManager.activeLayoutStoreSource, initial: false) { _, newValue in
            guard newValue == .beacon, beaconManager.activeLayoutStore != nil else { return }
            pendingStoreSelectionID = nil
            clearSearchAndDismissKeyboard()
            withAnimation(.snappy(duration: 0.28)) {
                isShowingStoreOverview = false
            }
        }
        .onChange(of: pendingLastStoreLayoutOpenRequest, initial: false) { _, _ in
            _ = openLastStoreLayoutIfRequested()
        }
        .onChange(of: beaconManager.isLoadingLayout, initial: false) { _, isLoading in
            guard !isLoading else { return }
            if shoppingSessionManager.activeListID != nil {
                shoppingSessionManager.sync(
                    listManager: shoppingListManager,
                    beaconManager: beaconManager
                )
                preloadUpcomingSessionUpsells()
            }
            if let pendingStoreSelectionID,
               beaconManager.activeLayoutStore?.id == pendingStoreSelectionID {
                self.pendingStoreSelectionID = nil
                clearSearchAndDismissKeyboard()
                withAnimation(.snappy(duration: 0.28)) {
                    isShowingStoreOverview = false
                }
            } else if pendingStoreSelectionID != nil {
                pendingStoreSelectionID = nil
            }
        }
        .onChange(of: searchText, initial: false) { _, newValue in
            let query = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.count > 2 {
                productSearch.searchProducts(query: query)
            } else {
                productSearch.clearSearch()
            }
        }
        .onChange(of: shoppingSessionManager.activeListID, initial: false) { _, newValue in
            guard newValue != nil else { return }
            targetGuidance.end()
            clearSearchAndDismissKeyboard()
            preloadUpcomingSessionUpsells()
        }
        .onChange(of: activeShoppingSnapshot?.currentStop?.id, initial: false) { _, _ in
            preloadUpcomingSessionUpsells()
        }
        .onChange(of: activeStore?.id, initial: false) { _, _ in
            preloadUpcomingSessionUpsells()
        }
        .onChange(of: targetProduct, initial: false) { _, newValue in
            targetGuidance.targetChanged(to: newValue)
            guard newValue == nil else { return }
            searchText = ""
        }
        .fullScreenCover(isPresented: $showARRoute) {
            ARRouteContainerView(beaconManager: beaconManager, navigationSession: navigationSession)
        }
        // The dimmed map is inactive while settings is modal. Keep its map labels
        // out of the accessibility tree as well (run 46287261279 exposed both trees).
        .accessibilityHidden(showSettings)
        .sheet(isPresented: $showSettings) {
            SettingsSheet(
                trackingMode: trackingModeBinding,
                mapScale: $mapScale,
                tapSetsTarget: Binding(
                    get: { beaconManager.tapSetsTarget },
                    set: { beaconManager.tapSetsTarget = $0 }
                ),
                canShowAR: navigationSession.navigationRoute.pointCount >= 2,
                userPosition: displayUserPosition,
                onShowAR: {
                    showSettings = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        showARRoute = true
                    }
                },
                debugLogText: beaconManager.debugLogText,
                onClearDebugLog: { beaconManager.clearDebugLog() }
            )
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showAnchorScanner) {
            AnchorScannerView(
                statusMessage: anchorScanStatusMessage,
                onPayload: handleScannedAnchorPayload,
                onClose: {
                    pendingAnchorScan = nil
                    showAnchorScanner = false
                }
            )
            .presentationDetents([.large])
            .alert(
                storeSwitchAlertTitle,
                isPresented: Binding(
                    get: { pendingStoreSwitchPayload != nil },
                    set: { if !$0 { pendingStoreSwitchPayload = nil } }
                )
            ) {
                if let target = storeSwitchTargetStore {
                    Button("Wechseln") {
                        // Der Scan wird nach dem Laden des Stores automatisch gesetzt; der Scanner bleibt offen.
                        if let payload = pendingStoreSwitchPayload {
                            pendingAnchorScan = PendingAnchorScan(payload: payload)
                        }
                        pendingStoreSwitchPayload = nil
                        anchorScanStatusMessage = "Filiale wird geladen …"
                        beaconManager.loadStoreLayout(storeId: target.id)
                    }
                    Button("Abbrechen", role: .cancel) {
                        pendingStoreSwitchPayload = nil
                    }
                } else {
                    Button("OK", role: .cancel) {
                        pendingStoreSwitchPayload = nil
                    }
                }
            } message: {
                if storeSwitchTargetStore == nil {
                    Text("Bitte wechsle zuerst in die passende Filiale.")
                }
            }
        }
    }

    private var storeSwitchTargetStore: MobileStoreSummary? {
        guard let code = pendingStoreSwitchPayload?.storeCode else { return nil }
        return beaconManager.mobileStores.first { $0.storeCode.lowercased() == code.lowercased() }
    }

    private var storeSwitchAlertTitle: String {
        if let target = storeSwitchTargetStore {
            return "Dieser Code gehört zu \(target.name). Wechseln?"
        }
        return "Dieser Code gehört zu einer anderen Filiale."
    }

    private func openAnchorScanner() {
        anchorScanStatusMessage = nil
        pendingAnchorScan = nil
        showAnchorScanner = true
    }

    private func handleScannedAnchorPayload(_ text: String) {
        // Waehrend der Wechsel-Abfrage und waehrend der Zielstore laedt, werden weitere Scans ignoriert
        // (der Scanner kann denselben Code erneut melden). Schliessen des Scanners hebt das auf.
        guard pendingStoreSwitchPayload == nil, pendingAnchorScan == nil else { return }

        let outcome = AnchorPayload.resolve(
            text,
            activeStoreCode: beaconManager.activeLayoutStore?.storeCode,
            anchors: beaconManager.shelves.filter(\.isAnchor)
        )

        switch outcome {
        case .setPosition(_, let point):
            anchorScanStatusMessage = nil
            nextTapSetsPosition = false
            beaconManager.setManualUserPosition(CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)))
            showAnchorScanner = false
        case .storeMismatch:
            anchorScanStatusMessage = nil
            pendingStoreSwitchPayload = AnchorPayload.parse(text)
        case .unknownAnchor, .invalid:
            anchorScanStatusMessage = "Unbekannter Code – bitte anderen Code scannen"
        }
    }

    /// Wertet einen wartenden Store-Wechsel-Scan aus, sobald das Layout der Ziel-Filiale aktiv ist.
    private func resolvePendingAnchorScan() {
        guard let pending = pendingAnchorScan else { return }
        // Scanner wurde zwischenzeitlich geschlossen: nichts mehr setzen.
        guard showAnchorScanner else {
            pendingAnchorScan = nil
            return
        }

        guard let outcome = pending.resolve(
            activeStoreCode: beaconManager.activeLayoutStore?.storeCode,
            anchors: beaconManager.shelves.filter(\.isAnchor)
        ) else {
            return
        }
        pendingAnchorScan = nil

        switch outcome {
        case .setPosition(_, let point):
            anchorScanStatusMessage = nil
            nextTapSetsPosition = false
            beaconManager.setManualUserPosition(CGPoint(x: CGFloat(point.x), y: CGFloat(point.y)))
            showAnchorScanner = false
        case .unknownAnchor, .invalid, .storeMismatch:
            anchorScanStatusMessage = "Unbekannter Code – bitte anderen Code scannen"
        }
    }

    @discardableResult
    private func openLastStoreLayoutIfRequested() -> Bool {
        guard pendingLastStoreLayoutOpenRequest != nil else { return false }

        // Keep the request while the store is still loading; the active-store change retries it.
        guard beaconManager.activeLayoutStore != nil else {
            return false
        }
        pendingLastStoreLayoutOpenRequest = nil

        pendingStoreSelectionID = nil
        clearSearchAndDismissKeyboard()
        withAnimation(.snappy(duration: 0.28)) {
            isShowingStoreOverview = false
        }
        return true
    }

    /// Map-first layout: the floor plan fills the screen; the controls float above it.
    /// Top: one bar (back, store, settings, search) and the position chip. Bottom: product or tour panel.
    /// Search results float over the map and never move it.
    private var indoorLayoutView: some View {
        GeometryReader { geo in
            let safeArea = geo.safeAreaInsets
            let screenWidth = geo.size.width + safeArea.leading + safeArea.trailing
            let availableWidth = max(220, screenWidth - 2 * IndooroTokens.Spacing.value8px)
            let basePixelsPerMeter = Double(availableWidth) / max(1.0, beaconManager.gridWidth)

            ZStack(alignment: .top) {
                MapView(
                    beaconManager: beaconManager,
                    navigationSession: navigationSession,
                    pixelsPerMeter: basePixelsPerMeter,
                    mapScale: $mapScale,
                    nextTapSetsPosition: $nextTapSetsPosition,
                    targetProduct: targetProduct,
                    shoppingStops: activeShoppingSnapshot?.orderedStops ?? [],
                    activeShoppingStopID: activeShoppingSnapshot?.currentStop?.id,
                    showsShoppingSession: activeShoppingSnapshot != nil,
                    topInset: safeArea.top + topChromeHeight,
                    bottomInset: safeArea.bottom + bottomPanelHeight,
                    fitBottomInset: safeArea.bottom,
                    showsDebugMapElements: showsDebugMapElements,
                    accessibilitySummary: mapAccessibilitySummary,
                    overviewRequest: overviewRequest,
                    isAwayFromOverview: $isAwayFromOverview
                )
                .background(Color(uiColor: .secondarySystemBackground))
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    mapTopChrome
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topChromeHeight = $0 }

                    Spacer(minLength: 0)

                    bottomCard
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomPanelHeight = $0 }
                }
                // Map overlay: cap the text size, otherwise the controls cover the map on small screens.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)

                searchResultsLayer
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            .onAppear { showTapHintBriefly(onlyOnce: true) }
            .onChange(of: beaconManager.tapSetsTarget, initial: false) { _, _ in showTapHintBriefly(onlyOnce: false) }
            .task(id: tapHintToken) {
                guard tapHintToken > 0 else { return }
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.3)) { showsTapHint = false }
            }
        }
    }

    private var storeOverviewView: some View {
        ZStack(alignment: .top) {
            Map(position: $storeCameraPosition) {
                UserAnnotation()

                ForEach(storePins) { pin in
                    Annotation(pin.store.name, coordinate: pin.coordinate) {
                        Button {
                            selectStore(pin.store)
                        } label: {
                            StorePinMarker(isLoading: pendingStoreSelectionID == pin.store.id)
                        }
                        .buttonStyle(.plain)
                        .disabled(pendingStoreSelectionID != nil)
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .ignoresSafeArea()

            LinearGradient(
                colors: [
                    Color(uiColor: .systemBackground).opacity(0.86),
                    Color(uiColor: .systemBackground).opacity(0.22),
                    .clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 180)
            .allowsHitTesting(false)
            .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                storeOverviewHeader
                    .padding(.horizontal, IndooroTokens.Spacing.value18px)
                    .padding(.top, IndooroTokens.Spacing.value10px)

                Spacer(minLength: 0)

                storeOverviewBottomPanel
            }

            if beaconManager.isLoadingMobileStores && beaconManager.mobileStores.isEmpty {
                ProgressView()
                    .controlSize(.large)
                    .padding(IndooroTokens.Spacing.value18px)
                    .background(MapFloatingSurface(cornerRadius: IndooroTokens.Radius.value16px))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var storeOverviewHeader: some View {
        HStack(spacing: IndooroTokens.Spacing.value12px) {
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value2px) {
                Text("Filialen")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)

                Text(storeOverviewSubtitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.a11ySecondaryText)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)

            Button {
                fitStorePins()
            } label: {
                Image(systemName: "location.viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(Circle().stroke(Color.primary.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filialen einpassen")

            Button {
                beaconManager.refreshMobileStores()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(Circle().stroke(Color.primary.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .disabled(beaconManager.isLoadingMobileStores)
            .accessibilityLabel("Filialen neu laden")

            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(Circle().stroke(Color.primary.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
    }

    @ViewBuilder
    private var storeOverviewBottomPanel: some View {
        if !storePins.isEmpty || !storesWithoutCoordinates.isEmpty {
            VStack(spacing: 0) {
                if !storePins.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: IndooroTokens.Spacing.value10px) {
                            ForEach(storePins) { pin in
                                StoreOverviewCard(
                                    store: pin.store,
                                    isLoading: pendingStoreSelectionID == pin.store.id,
                                    accent: accent,
                                    action: { selectStore(pin.store) }
                                )
                            }
                        }
                        .padding(.horizontal, IndooroTokens.Spacing.value16px)
                        .padding(.vertical, IndooroTokens.Spacing.value12px)
                    }
                }

                if !storesWithoutCoordinates.isEmpty {
                    storesWithoutCoordinatesChipRow
                }
            }
            .background(.ultraThinMaterial)
        } else if let message = beaconManager.mobileStoresErrorMessage {
            HStack(spacing: IndooroTokens.Spacing.value10px) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.headline)
                    .foregroundStyle(Color.a11yWarningText)

                Text(message)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                Button {
                    beaconManager.refreshMobileStores()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .accessibilityLabel("Erneut laden")
            }
            .padding(IndooroTokens.Spacing.value14px)
            .background(MapFloatingSurface(cornerRadius: IndooroTokens.Radius.value18px))
            .padding(.horizontal, IndooroTokens.Spacing.value16px)
            .padding(.bottom, IndooroTokens.Spacing.value12px)
        }
    }

    /// Aktive Filialen ohne Kartenposition. Auswahl läuft über dieselbe `selectStore`-Aktion wie bei den Pins.
    private var storesWithoutCoordinatesChipRow: some View {
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value6px) {
            Text("Ohne Kartenposition")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.a11ySecondaryText)
                .padding(.horizontal, IndooroTokens.Spacing.value16px)
                .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: IndooroTokens.Spacing.value8px) {
                    ForEach(storesWithoutCoordinates) { store in
                        Button {
                            selectStore(store)
                        } label: {
                            HStack(spacing: IndooroTokens.Spacing.value6px) {
                                if pendingStoreSelectionID == store.id {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: "storefront.fill")
                                        .font(.caption.weight(.bold))
                                }
                                Text(store.name)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(accent)
                            .padding(.horizontal, IndooroTokens.Spacing.value12px)
                            .frame(minHeight: 44)
                            .background(accent.opacity(0.11), in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(pendingStoreSelectionID != nil)
                        .accessibilityLabel("\(store.name), \(store.displaySubtitle)")
                        .accessibilityIdentifier("storeChip-\(store.storeCode)")
                    }
                }
                .padding(.horizontal, IndooroTokens.Spacing.value16px)
            }
        }
        .padding(.vertical, IndooroTokens.Spacing.value10px)
    }

    /// Top chrome: one floating bar with back, store name, settings and search, then the position chip.
    private var mapTopChrome: some View {
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
            VStack(spacing: 0) {
                mapPageHeader

                Divider()
                    .padding(.horizontal, IndooroTokens.Spacing.value14px)

                searchField
            }
            .background(MapGlassSurface(cornerRadius: IndooroTokens.Radius.value22px))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { searchBarHeight = $0 }

            mapStatusRow
        }
        .padding(.horizontal, IndooroTokens.Spacing.value12px)
        .padding(.top, IndooroTokens.Spacing.value4px)
    }

    /// The title already shows the store name; the subtitle keeps only status and date.
    private var headerStatusText: String {
        let description = beaconManager.activeLayoutDescription
        guard let name = beaconManager.activeLayoutStoreName,
              description.hasPrefix("\(name) • ") else { return description }
        return String(description.dropFirst(name.count + 3))
    }

    /// Only an unusual plan source earns a second header line (offline copy, fallback plan).
    /// The regular "Aktive Filiale • date" line is noise on the map.
    private var headerNoticeText: String? {
        let status = headerStatusText
        guard beaconManager.appliedLayoutIsFallback || status.contains("Offline") else { return nil }
        return status
    }

    private var mapPageHeader: some View {
        HStack(alignment: .center, spacing: IndooroTokens.Spacing.value4px) {
            Button {
                showStoreOverview()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Zur Filialübersicht")

            VStack(alignment: .leading, spacing: 0) {
                Text(beaconManager.activeLayoutStoreName ?? "Marktkarte")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)

                if let headerNoticeText {
                    Text(headerNoticeText)
                        .font(.caption)
                        .foregroundStyle(Color.a11ySecondaryText)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)

            if beaconManager.appliedLayoutIsFallback {
                Label("Ersatzplan", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.a11yWarningText)
                    .lineLimit(1)
                    .padding(.horizontal, IndooroTokens.Spacing.value10px)
                    .padding(.vertical, IndooroTokens.Spacing.value6px)
                    .background(Color.a11yWarningText.opacity(0.12), in: Capsule())
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Warnung: Ersatzplan, kein aktueller Marktplan")
            }

            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
        .padding(.horizontal, IndooroTokens.Spacing.value4px)
        .padding(.vertical, IndooroTokens.Spacing.value2px)
    }

    private var searchField: some View {
        HStack(spacing: IndooroTokens.Spacing.value10px) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.a11ySecondaryText)
                .accessibilityHidden(true)

            TextField("Produkt suchen", text: $searchText,
                      prompt: Text("Produkt suchen").foregroundColor(Color.a11ySecondaryText))
                .textFieldStyle(.plain)
                .lineLimit(1)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button {
                    clearSearchAndDismissKeyboard()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.body)
                        .foregroundStyle(Color.a11ySecondaryText)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Suche löschen")
            }
        }
        .padding(.leading, IndooroTokens.Spacing.value16px)
        .padding(.trailing, searchText.isEmpty ? IndooroTokens.Spacing.value16px : IndooroTokens.Spacing.value4px)
        .frame(minHeight: 48)
    }

    /// Whether a tap on the map does something (target, position); mirrors MapView's tap layer.
    private var mapTapIsActive: Bool {
        showsDebugMapElements || !beaconManager.tapSetsTarget || nextTapSetsPosition
    }

    /// Position chip on the left, tap hint on the right. Both float over the map.
    private var mapStatusRow: some View {
        Group {
            if nextTapSetsPosition {
                // While the user picks a spot, the hint (with cancel) replaces the position chip.
                HStack(spacing: 0) {
                    mapTapHint
                    Spacer(minLength: 0)
                }
            } else {
                let showsHint = showsTapHint && mapTapIsActive
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: IndooroTokens.Spacing.value8px) {
                        positionControl
                        Spacer(minLength: 0)
                        if showsHint { mapTapHint.transition(.opacity) }
                        if showsOverviewButton(hintVisible: showsHint) { overviewButton.transition(.opacity) }
                    }
                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
                        HStack(alignment: .top, spacing: IndooroTokens.Spacing.value8px) {
                            positionControl
                            Spacer(minLength: 0)
                            if showsOverviewButton(hintVisible: showsHint) { overviewButton.transition(.opacity) }
                        }
                        if showsHint { mapTapHint.transition(.opacity) }
                    }
                }
            }
        }
        .animation(.snappy(duration: 0.25), value: nextTapSetsPosition)
        .animation(.snappy(duration: 0.25), value: beaconManager.isPositionTrusted)
        .animation(.snappy(duration: 0.25), value: isAwayFromOverview)
    }

    /// Hidden while the user picks a spot or the tap hint is shown, so the row stays uncrowded.
    private func showsOverviewButton(hintVisible: Bool) -> Bool {
        isAwayFromOverview && !nextTapSetsPosition && !hintVisible
    }

    /// Round glass button, shown only while the map is zoomed in or panned away from the whole-store view.
    private var overviewButton: some View {
        Button {
            overviewRequest += 1
        } label: {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.a11yBrandGreenText)
                .frame(width: 44, height: 44)
                .background(MapGlassSurface(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ganzen Markt zeigen")
        .accessibilityIdentifier("mapOverviewButton")
    }

    /// One control for everything about the own position. Untrusted: a warning chip; trusted: a round button.
    /// Both open the same menu with "Ich bin hier" (tap on the map) and "QR-Code scannen".
    private var positionControl: some View {
        Menu {
            Button {
                nextTapSetsPosition = true
            } label: {
                Label("Ich bin hier", systemImage: "hand.tap")
            }

            Button {
                openAnchorScanner()
            } label: {
                Label("QR-Code scannen", systemImage: "qrcode.viewfinder")
            }
        } label: {
            if beaconManager.isPositionTrusted {
                Image(systemName: nextTapSetsPosition ? "location.fill" : "location")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.a11yBrandGreenText)
                    .frame(width: 44, height: 44)
                    .background(MapGlassSurface(cornerRadius: 22))
            } else {
                HStack(spacing: IndooroTokens.Spacing.value6px) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.a11yWarningText)

                    Text(navigationSession.navigationStatusMessage ?? "Position ungenau")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    Text("Festlegen")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.a11yBrandGreenText)
                        .fixedSize()
                }
                .padding(.horizontal, IndooroTokens.Spacing.value14px)
                .frame(minHeight: 44)
                .background(MapGlassSurface(cornerRadius: 22))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(beaconManager.isPositionTrusted
            ? "Position festlegen"
            : "\(navigationSession.navigationStatusMessage ?? "Position ungenau"), festlegen")
        .accessibilityIdentifier(beaconManager.isPositionTrusted ? "positionMenu" : "positionBanner")
    }

    private var mapTapHintTitle: String {
        if nextTapSetsPosition { return "Tippe auf deinen Standort" }
        return beaconManager.tapSetsTarget ? "Tippen setzt Ziel" : "Tippen setzt Position"
    }

    private var mapTapHint: some View {
        HStack(spacing: IndooroTokens.Spacing.value6px) {
            Image(systemName: "hand.tap")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.a11yWarningText)
                .accessibilityHidden(true)

            Text(mapTapHintTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.a11yWarningText)
                .fixedSize(horizontal: false, vertical: true)

            if nextTapSetsPosition {
                Button {
                    nextTapSetsPosition = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.a11ySecondaryText)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Abbrechen")
            }
        }
        .padding(.leading, IndooroTokens.Spacing.value12px)
        .padding(.trailing, nextTapSetsPosition ? IndooroTokens.Spacing.value4px : IndooroTokens.Spacing.value12px)
        .frame(minHeight: 44)
        .background(MapGlassSurface(cornerRadius: 22))
        .accessibilityElement(children: .contain)
    }

    /// Shows the tap hint for a few seconds: once per app run when the map opens, and again only when
    /// the tap mode changes in the settings.
    private func showTapHintBriefly(onlyOnce: Bool) {
        guard mapTapIsActive, !(onlyOnce && Self.tapHintShown) else { return }
        Self.tapHintShown = true
        withAnimation(.easeOut(duration: 0.2)) { showsTapHint = true }
        tapHintToken += 1
    }

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var showsSearchPanel: Bool {
        productSearch.isSearching || !productSearch.searchResults.isEmpty || trimmedSearchText.count > 2
    }

    /// Search results float right under the search bar, above the map and the position chip.
    private var searchResultsLayer: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: searchBarHeight + IndooroTokens.Spacing.value4px + IndooroTokens.Spacing.value8px)
                .allowsHitTesting(false)

            if showsSearchPanel {
                searchResultsPanel
                    .padding(.horizontal, IndooroTokens.Spacing.value12px)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Spacer(minLength: 0)
                .allowsHitTesting(false)
        }
        .animation(.snappy(duration: 0.22), value: showsSearchPanel)
    }

    private var searchResultRows: some View {
        LazyVStack(spacing: IndooroTokens.Spacing.value10px) {
            ForEach(productSearch.searchResults, id: \.self) { product in
                ProductSearchRow(
                    product: product,
                    isInShoppingList: shoppingListManager.containsProduct(product),
                    navigateLabel: "Auf Karte zeigen",
                    shelfName: ShelfLocationDescriptor.make(layoutCode: product.layoutCode, shelves: beaconManager.shelves)?.primary,
                    onNavigate: {
                        onNavigateToProduct(product)
                        clearSearchAndDismissKeyboard()
                    },
                    onAddToList: { onAddToList(product) },
                    sitsOnMaterial: true
                )
            }
        }
        .padding(IndooroTokens.Spacing.value10px)
    }

    private var searchResultsPanel: some View {
        Group {
            if !productSearch.searchResults.isEmpty {
                if productSearch.searchResults.count <= 2 {
                    searchResultRows
                } else {
                    ScrollView { searchResultRows }
                        .frame(maxHeight: 360)
                }
            } else if productSearch.isSearching {
                HStack(spacing: IndooroTokens.Spacing.value10px) {
                    ProgressView()
                    Text("Produkte werden gesucht …")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.a11ySecondaryText)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, IndooroTokens.Spacing.value16px)
                .frame(minHeight: 48)
            } else {
                // Compact on purpose: a full-height empty state would cover the map.
                HStack(alignment: .top, spacing: IndooroTokens.Spacing.value12px) {
                    Image(systemName: "magnifyingglass")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.a11ySecondaryText)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                        Text("Keine Produkte gefunden")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .accessibilityAddTraits(.isHeader)
                        Text("Probiere einen anderen Suchbegriff oder suche in der Planung über Kategorien.")
                            .font(.caption)
                            .foregroundStyle(Color.a11ySecondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }
                .padding(IndooroTokens.Spacing.value16px)
                .accessibilityElement(children: .combine)
            }
        }
        .background(MapGlassSurface(cornerRadius: IndooroTokens.Radius.value22px))
    }

    /// Erledigt-Pfad (auch fuer „Ja, erledigt“ des Ankunftsvorschlags): bestehende Route ueber den Session-Manager.
    private func completeCurrentStop() {
        let completedStop = activeShoppingSnapshot?.currentStop
        shoppingSessionManager.markCurrentStopDone(
            listManager: shoppingListManager,
            beaconManager: beaconManager
        )
        requestUpsellForCompletedStop(completedStop)
    }

    /// Nicht blockierender Vorschlag oberhalb des Tour-Panels; die Erledigt-Schaltfläche bleibt frei.
    private func arrivalSuggestionBanner(_ suggestion: ArrivalSuggestion) -> some View {
        let question = "Bist du bei \(suggestion.title)?"
        return VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value8px) {
            Text(question)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: IndooroTokens.Spacing.value8px) {
                Button {
                    // Bestaetigt: der Detektor zaehlt, danach der bestehende Erledigt-Pfad.
                    if navigationSession.acceptArrivalSuggestion() != nil {
                        completeCurrentStop()
                    }
                } label: {
                    Text("Ja, erledigt")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(accent, in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))
                .accessibilityIdentifier("arrivalSuggestionYes")

                Button {
                    navigationSession.rejectArrivalSuggestion()
                } label: {
                    Text("Noch nicht")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value12px, style: .continuous))
                .accessibilityIdentifier("arrivalSuggestionNo")
            }
        }
        .padding(IndooroTokens.Spacing.value12px)
        .background(MapGlassSurface())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(question)
        .accessibilityIdentifier("arrivalSuggestion")
        .onAppear {
            AccessibilityNotification.Announcement(question).post()
        }
    }

    @ViewBuilder
    private var bottomCard: some View {
        if let snapshot = activeShoppingSnapshot {
            VStack(spacing: IndooroTokens.Spacing.value8px) {
                if let suggestion = navigationSession.arrivalSuggestion {
                    arrivalSuggestionBanner(suggestion)
                }
                ShoppingSessionPanel(
                    snapshot: snapshot,
                    routeOriginText: routeOriginText,
                    locationText: { stop in stopLocationText(for: stop) },
                    onOpenList: { router.open(.shopping) },
                    onMarkCurrentStopDone: {
                        completeCurrentStop()
                    },
                    onSkipCurrentStop: {
                        let skippedStop = activeShoppingSnapshot?.currentStop
                        shoppingSessionManager.skipCurrentStop(
                            listManager: shoppingListManager,
                            beaconManager: beaconManager
                        )
                        requestUpsellForCompletedStop(skippedStop)
                    },
                    onToggleMode: {
                        shoppingSessionManager.toggleRouteMode(
                            listManager: shoppingListManager,
                            beaconManager: beaconManager
                        )
                    },
                    onReplan: {
                        shoppingSessionManager.replan(
                            listManager: shoppingListManager,
                            beaconManager: beaconManager
                        )
                    }
                )
            }
            .padding(.horizontal, IndooroTokens.Spacing.value12px)
            .padding(.bottom, IndooroTokens.Spacing.value8px)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let target = targetProduct {
            Group {
                if targetGuidance.isActive(for: target) {
                    targetRoutePanel(target)
                } else {
                    productPanel(target)
                }
            }
            .padding(.horizontal, IndooroTokens.Spacing.value12px)
            .padding(.bottom, IndooroTokens.Spacing.value8px)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .onChange(of: target) { _, _ in isProductPanelExpanded = false }
        } else {
            Color.clear
                .frame(height: 0)
        }
    }

    /// Product bottom sheet with two detents. Collapsed peek: name, shelf, "Route starten".
    /// Expanded: shelf detail, price and route origin. Drag the handle or tap it to switch.
    private func productPanel(_ target: Product) -> some View {
        let isAlreadyInList = shoppingListManager.containsProduct(target)
        let shelfDescriptor = ShelfLocationDescriptor.make(layoutCode: target.layoutCode, shelves: beaconManager.shelves)

        return VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { isProductPanelExpanded.toggle() }
            } label: {
                Capsule()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 36, height: 5)
                    .frame(maxWidth: .infinity, minHeight: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, -IndooroTokens.Spacing.value6px)
            .accessibilityLabel(isProductPanelExpanded ? "Details ausblenden" : "Details einblenden")
            .accessibilityIdentifier("productPanelHandle")

            HStack(alignment: .top, spacing: IndooroTokens.Spacing.value12px) {
                Image(systemName: "cart.circle.fill")
                    .font(.system(size: targetIconSize))
                    .foregroundStyle(.white, routeAccent)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value2px) {
                    Text(target.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if let shelfDescriptor {
                        Text(shelfDescriptor.primary)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                    } else {
                        Label(ShelfLocationDescriptor.notInTestAreaText, systemImage: "exclamationmark.triangle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.a11yWarningText)
                    }
                }

                Spacer(minLength: 0)

                closeTargetButton
            }

            if isProductPanelExpanded {
                VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                    if let detail = shelfDescriptor?.detail {
                        Label(detail, systemImage: "square.stack.3d.up")
                            .font(.subheadline)
                            .foregroundStyle(Color.a11ySecondaryText)
                    }

                    #if DEBUG
                    if let debugCode = shelfDescriptor?.debugCode {
                        Text(debugCode)
                            .font(.caption2)
                            .foregroundStyle(Color.a11ySecondaryText)
                            .lineLimit(1)
                    }
                    #endif

                    Label(PriceText.format(target.price), systemImage: "eurosign.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.a11yBrandGreenText)

                    if let routeOriginText {
                        Label(routeOriginText, systemImage: "figure.walk")
                            .font(.subheadline)
                            .foregroundStyle(Color.a11ySecondaryText)
                    }
                }
                .padding(.leading, targetIconSize + IndooroTokens.Spacing.value12px)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            HStack(spacing: IndooroTokens.Spacing.value10px) {
                Button {
                    startRouteToTarget(target)
                } label: {
                    Label("Route starten", systemImage: "location.north.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(shelfDescriptor == nil)
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(accent, in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value14px, style: .continuous))
                .opacity(shelfDescriptor == nil ? 0.5 : 1)

                if isAlreadyInList {
                    MapInfoPill(title: "Geplant", systemImage: "checkmark.circle.fill", tint: Color.a11yBrandGreenText)
                } else {
                    Button {
                        onAddToList(target)
                    } label: {
                        // At accessibility sizes the icon alone leaves "Route starten" room for its label;
                        // VoiceOver still reads "Einplanen".
                        Label("Einplanen", systemImage: "plus")
                            .labelStyle(PlanLabelStyle(iconOnly: dynamicTypeSize.isAccessibilitySize))
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, IndooroTokens.Spacing.value14px)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Einplanen")
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.a11yBrandGreenText)
                    .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value14px, style: .continuous))
                }
            }
        }
        .padding(.horizontal, IndooroTokens.Spacing.value14px)
        .padding(.top, IndooroTokens.Spacing.value10px)
        .padding(.bottom, IndooroTokens.Spacing.value14px)
        .background(MapGlassSurface(cornerRadius: IndooroTokens.Radius.value28px))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onEnded { value in
                    let dy = value.translation.height
                    guard abs(dy) > 24 else { return }
                    withAnimation(.snappy(duration: 0.25)) { isProductPanelExpanded = dy < 0 }
                }
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("productPanel")
    }

    /// Compact panel while a route to a single product runs: direction, stop text, distance, stop button.
    private func targetRoutePanel(_ target: Product) -> some View {
        let shelfText = ShelfLocationDescriptor.make(layoutCode: target.layoutCode, shelves: beaconManager.shelves)?.primary

        return VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
            HStack(alignment: .top, spacing: IndooroTokens.Spacing.value8px) {
                targetGuidanceRow(target, shelfText: shelfText)
                closeTargetButton
            }

            Button {
                withAnimation { targetGuidance.end() }
            } label: {
                Label("Route beenden", systemImage: "stop.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.a11yBrandGreenText)
            .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value14px, style: .continuous))
        }
        .padding(IndooroTokens.Spacing.value14px)
        .background(MapGlassSurface(cornerRadius: IndooroTokens.Radius.value28px))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("routePanel")
    }

    private var closeTargetButton: some View {
        Button {
            withAnimation {
                targetProduct = nil
            }
        } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.a11ySecondaryText)
                .frame(width: 30, height: 30)
                .background(Color.primary.opacity(0.07), in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ziel entfernen")
    }

    /// Visible result of "Route starten": direction arrow, stop text and remaining distance.
    private func targetGuidanceRow(_ target: Product, shelfText: String?) -> some View {
        HStack(spacing: IndooroTokens.Spacing.value10px) {
            Image(systemName: "arrow.up.circle.fill")
                .font(.system(size: targetIconSize))
                .foregroundStyle(.white, accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                Text(TargetGuidance.stopText(productName: target.name, shelfText: shelfText))
                    .font(.subheadline.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)

                targetStatusPill
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("targetGuidance")
        .onAppear {
            AccessibilityNotification.Announcement(
                TargetGuidance.stopText(productName: target.name, shelfText: shelfText)
            ).post()
        }
    }

    private var trackingModeBinding: Binding<TrackingMode> {
        Binding(
            get: { beaconManager.trackingMode },
            set: { beaconManager.setTrackingMode($0) }
        )
    }

    private var storePins: [StoreMapPin] {
        beaconManager.mobileStores.compactMap { store in
            guard let coordinate = coordinate(for: store) else {
                return nil
            }
            return StoreMapPin(store: store, coordinate: coordinate)
        }
    }

    /// Aktive Filialen ohne gültige Koordinate; sie erscheinen nur in der Chip-Zeile „Ohne Kartenposition“.
    private var storesWithoutCoordinates: [MobileStoreSummary] {
        beaconManager.mobileStores.filter { coordinate(for: $0) == nil }
    }

    private var storeOverviewSubtitle: String {
        if beaconManager.isLoadingMobileStores && beaconManager.mobileStores.isEmpty {
            return "Filialen werden geladen"
        }
        let count = beaconManager.mobileStores.count
        return count == 1 ? "1 Filiale" : "\(count) Filialen"
    }

    private var activeRouteDistanceMeters: Double? {
        if navigationSession.remainingRoute.pointCount > 1 {
            return Double(navigationSession.remainingRouteLength)
        }

        guard let user = displayUserPosition, let target = navigationSession.targetPosition else {
            return nil
        }
        return hypot(target.x - user.x, target.y - user.y)
    }

    private func clearSearchAndDismissKeyboard() {
        searchText = ""
        productSearch.clearSearch()
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil, from: nil, for: nil
        )
    }

    /// Fresh launch without an active store: a tour start asks for the map, so use the only released store.
    private func selectOnlyStoreIfOpenRequested() {
        guard pendingLastStoreLayoutOpenRequest != nil,
              beaconManager.activeLayoutStore == nil,
              beaconManager.mobileStores.count == 1,
              let store = beaconManager.mobileStores.first else { return }
        selectStore(store)
    }

    private func selectStore(_ store: MobileStoreSummary) {
        guard pendingStoreSelectionID == nil else {
            return
        }

        upsellStore.authorizePlanPreloading(for: store, reason: "manual_store_tap")
        pendingStoreSelectionID = store.id
        targetProduct = nil
        navigationSession.clearTarget()
        beaconManager.loadStoreLayout(storeId: store.id)
    }

    private func requestUpsellForCompletedStop(_ stop: ShoppingStop?) {
        guard let stop,
              let activeListID = shoppingSessionManager.activeListID,
              let list = shoppingListManager.list(with: activeListID) else {
            return
        }

        upsellStore.showOpportunity(
            opportunityId: UpsellModel.stationOpportunityId(for: stop),
            checkedItems: stop.items,
            list: list,
            store: activeStore,
            source: "shopping_session"
        )
        preloadUpcomingSessionUpsells()
    }

    private func preloadUpcomingSessionUpsells() {
        guard let activeListID = shoppingSessionManager.activeListID,
              let list = shoppingListManager.list(with: activeListID) else {
            return
        }
        upsellStore.preloadPlan(
            for: list,
            stops: activeShoppingSnapshot?.orderedStops ?? [],
            unresolvedItems: activeShoppingSnapshot?.unresolvedItems ?? [],
            store: activeStore,
            source: "shopping_session"
        )
    }

    /// The shopper opened this store's map earlier and its layout is still the active one.
    private var stillShowsOpenedStore: Bool {
        guard let opened = Self.openedStoreID else { return false }
        return beaconManager.activeLayoutStore?.id == opened
    }

    private func showStoreOverview() {
        Self.openedStoreID = nil
        pendingStoreSelectionID = nil
        nextTapSetsPosition = false
        targetProduct = nil
        clearSearchAndDismissKeyboard()
        withAnimation(.snappy(duration: 0.28)) {
            isShowingStoreOverview = true
        }
        fitStorePins()
    }

    private func fitStorePins() {
        let region = region(for: storePins)
        withAnimation(.easeInOut(duration: 0.25)) {
            storeCameraPosition = .region(region)
        }
    }

    private func region(for pins: [StoreMapPin]) -> MKCoordinateRegion {
        guard !pins.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 48.3069, longitude: 14.2858),
                span: MKCoordinateSpan(latitudeDelta: 0.34, longitudeDelta: 0.48)
            )
        }

        let latitudes = pins.map(\.coordinate.latitude)
        let longitudes = pins.map(\.coordinate.longitude)
        let minLatitude = latitudes.min() ?? 48.3069
        let maxLatitude = latitudes.max() ?? 48.3069
        let minLongitude = longitudes.min() ?? 14.2858
        let maxLongitude = longitudes.max() ?? 14.2858
        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.045, (maxLatitude - minLatitude) * 1.8 + 0.035),
            longitudeDelta: max(0.055, (maxLongitude - minLongitude) * 1.8 + 0.045)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    /// Kartenposition einer Filiale; `nil` ohne gültige Koordinate (keine Pins, kein Kamera-Fit).
    private func coordinate(for store: MobileStoreSummary) -> CLLocationCoordinate2D? {
        guard let valid = store.validCoordinate else { return nil }
        return CLLocationCoordinate2D(latitude: valid.latitude, longitude: valid.longitude)
    }

    /// Name des Routen-Ursprungs; nil bei vertrauenswuerdiger Position oder ohne Route.
    private var routeOriginName: String? {
        guard navigationSession.navigationRoute.pointCount >= 2 else { return nil }
        switch navigationSession.routeOriginKind {
        case .position:
            return nil
        case .entrance:
            return "Eingang"
        case .lastStop(let title):
            return title
        }
    }

    /// Herkunft der aktiven Route in Kundensprache; nil bei vertrauenswuerdiger Position oder ohne Route.
    private var routeOriginText: String? {
        routeOriginName.map { "Route ab \($0)" }
    }

    /// Standorttext eines Stopps: Regal des ersten Artikels mit layoutCode.
    private func stopLocationText(for stop: ShoppingStop) -> String? {
        guard let layoutCode = stop.items.compactMap(\.layoutCode).first else { return nil }
        return ShelfLocationDescriptor.make(layoutCode: layoutCode, shelves: beaconManager.shelves)?.primary
    }

    private func startRouteToTarget(_ target: Product) {
        beaconManager.setTargetProduct(target)
        targetProduct = target
        withAnimation { targetGuidance.start(target) }
    }

    private var targetStatusPill: some View {
        Group {
            if let targetRouteDistanceText {
                MapInfoPill(title: targetRouteDistanceText, systemImage: "figure.walk", tint: .a11yRouteBlueText)
            } else {
                MapInfoPill(title: "Ziel ist auf der Karte markiert", systemImage: "location", tint: .a11yRouteBlueText)
            }
        }
    }

}

private struct StoreMapPin: Identifiable {
    let store: MobileStoreSummary
    let coordinate: CLLocationCoordinate2D

    var id: UUID {
        store.id
    }
}

private struct StorePinMarker: View {
    let isLoading: Bool
    @ScaledMetric(relativeTo: .body) private var storeIconSize: CGFloat = IndooroTokens.FontSize.value18px

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.00, green: 0.43, blue: 0.36).opacity(0.16))
                .frame(width: 46, height: 46)

            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .padding(IndooroTokens.Spacing.value10px)
                    .background(Color(uiColor: .systemBackground), in: Circle())
            } else {
                ZStack {
                    Circle()
                        .fill(Color(red: 0.00, green: 0.43, blue: 0.36))
                        .frame(width: 36, height: 36)

                    Image(systemName: "storefront.fill")
                        .font(.system(size: storeIconSize, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
            }
        }
    }
}

private struct StoreOverviewCard: View {
    let store: MobileStoreSummary
    let isLoading: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
                HStack(alignment: .top, spacing: IndooroTokens.Spacing.value10px) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(0.12))
                            .frame(width: 34, height: 34)

                        if isLoading {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "storefront.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(accent)
                        }
                    }

                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value3px) {
                        Text(store.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text(store.displaySubtitle)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.a11ySecondaryText)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: IndooroTokens.Spacing.value6px) {
                    Text(store.storeCode)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.a11ySecondaryText)
                }
            }
            .frame(width: 220, alignment: .leading)
            .padding(IndooroTokens.Spacing.value14px)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value16px, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: IndooroTokens.Radius.value16px, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .accessibilityIdentifier("storeCard-\(store.storeCode)")
    }
}

private struct MapFloatingSurface: View {
    var cornerRadius: CGFloat = IndooroTokens.Radius.value22px

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(uiColor: .systemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.primary.opacity(0.055), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.06), radius: 18, y: 9)
    }
}

private struct MapInfoPill: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: IndooroTokens.Spacing.value6px) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, IndooroTokens.Spacing.value12px)
        .padding(.vertical, IndooroTokens.Spacing.value9px)
        .background(tint.opacity(0.11), in: Capsule())
    }
}

/// Floating control surface over the map: system material, hairline edge and a soft shadow.
private struct MapGlassSurface: View {
    var cornerRadius: CGFloat = IndooroTokens.Radius.value22px

    var body: some View {
        if #available(iOS 26.0, *) {
            // System glass on iOS 26: refracts the map behind it and brings its own edge and shadow.
            Color.clear
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.regularMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        }
    }
}

private struct PlanLabelStyle: LabelStyle {
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon
        } else {
            HStack(spacing: IndooroTokens.Spacing.value6px) {
                configuration.icon
                configuration.title
            }
        }
    }
}
