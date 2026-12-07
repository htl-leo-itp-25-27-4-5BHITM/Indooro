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
    @State private var nextTapSetsPosition = false
    @State private var showAnchorScanner = false
    @State private var anchorScanStatusMessage: String?
    /// Payload eines Scans einer anderen Filiale; solange gesetzt, zeigt ein Alert den Wechsel an.
    @State private var pendingStoreSwitchPayload: AnchorPayload?
    /// Gescannter Anker, der nach dem Store-Wechsel automatisch gesetzt wird.
    @State private var pendingAnchorScan: PendingAnchorScan?
    @State private var pendingStoreSelectionID: UUID?
    @State private var storeCameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 48.3069, longitude: 14.2858),
            span: MKCoordinateSpan(latitudeDelta: 0.34, longitudeDelta: 0.48)
        )
    )

    private let accent = Color(red: 0.00, green: 0.43, blue: 0.36)
    private let routeAccent = Color(red: 0.15, green: 0.57, blue: 0.88)
    @ScaledMetric(relativeTo: .title) private var targetIconSize: CGFloat = 38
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
                    || hasActiveTourStore)
            }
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

    private var indoorLayoutView: some View {
        GeometryReader { geo in
            let availableWidth = max(220, geo.size.width - 44)
            let basePixelsPerMeter = Double(availableWidth) / max(1.0, beaconManager.gridWidth)

            ZStack {
                MapScreenBackground(accent: accent)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    toolbarArea
                        // Map overlay: cap the text size, otherwise the controls push the map off small screens.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .zIndex(2)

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
                        topInset: 0,
                        bottomInset: 0,
                        showsDebugMapElements: showsDebugMapElements,
                        accessibilitySummary: mapAccessibilitySummary
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()

                    bottomCard
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .background(MapScreenBackground(accent: accent))
                        .zIndex(3)
                }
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

    @ViewBuilder
    private var toolbarArea: some View {
        VStack(spacing: IndooroTokens.Spacing.value10px) {
            mapPageHeader

            indoorPositionControls

            searchBarCard

            if productSearch.isSearching {
                HStack(spacing: IndooroTokens.Spacing.value10px) {
                    ProgressView()
                        .scaleEffect(0.9)

                    Text("Produkte werden gesucht …")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.a11ySecondaryText)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, IndooroTokens.Spacing.value16px)
                .padding(.vertical, IndooroTokens.Spacing.value12px)
                .background(MapFloatingSurface())
            }

            if !productSearch.searchResults.isEmpty {
                searchResultsCard
            } else if searchText.trimmingCharacters(in: .whitespacesAndNewlines).count > 2, !productSearch.isSearching {
                ContentUnavailableView(
                    "Keine Produkte gefunden",
                    systemImage: "magnifyingglass",
                    description: Text("Probiere einen anderen Suchbegriff oder suche in der Planung über Kategorien.")
                )
                .padding(.horizontal, IndooroTokens.Spacing.value8px)
                .padding(.vertical, IndooroTokens.Spacing.value14px)
                .background(MapFloatingSurface())
            }
        }
        .padding(.horizontal, IndooroTokens.Spacing.value18px)
        .padding(.top, IndooroTokens.Spacing.value10px)
    }

    /// The title already shows the store name; the subtitle keeps only status and date.
    private var headerStatusText: String {
        let description = beaconManager.activeLayoutDescription
        guard let name = beaconManager.activeLayoutStoreName,
              description.hasPrefix("\(name) • ") else { return description }
        return String(description.dropFirst(name.count + 3))
    }

    private var mapPageHeader: some View {
        HStack(alignment: .center, spacing: IndooroTokens.Spacing.value12px) {
            Button {
                showStoreOverview()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(Circle().stroke(Color.primary.opacity(0.06), lineWidth: 1))
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Zur Filialübersicht")

            VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value2px) {
                Text(beaconManager.activeLayoutStoreName ?? "Marktkarte")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .accessibilityAddTraits(.isHeader)

                Text(headerStatusText)
                    .font(.subheadline)
                    .foregroundStyle(Color.a11ySecondaryText)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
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
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .overlay(
                        Circle()
                            .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
        }
        .padding(.horizontal, IndooroTokens.Spacing.value2px)
    }

    private var indoorPositionControls: some View {
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value10px) {
            // At accessibility sizes the banner already offers both actions; do not show them twice
            // during a tour, otherwise the tour panel no longer fits on small iPhones.
            if !(dynamicTypeSize.isAccessibilitySize && activeShoppingSnapshot != nil && !beaconManager.isPositionTrusted) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: IndooroTokens.Spacing.value8px) { positionButtons }
                    VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) { positionButtons }
                }
            }

            if !beaconManager.isPositionTrusted {
                untrustedPositionBanner
            }
        }
        .padding(.horizontal, IndooroTokens.Spacing.value2px)
    }

    @ViewBuilder
    private var positionButtons: some View {
        Button {
            nextTapSetsPosition.toggle()
        } label: {
            Label("Ich bin hier", systemImage: "location.fill")
                .fixedSize(horizontal: false, vertical: true)
                .font(.caption.weight(.semibold))
                .foregroundStyle(nextTapSetsPosition ? IndooroTokens.Color.paletteHexFfffff : Color.a11yBrandGreenText)
                .padding(.horizontal, IndooroTokens.Spacing.value12px)
                .padding(.vertical, IndooroTokens.Spacing.value9px)
                .background(
                    nextTapSetsPosition ? accent : accent.opacity(0.11),
                    in: Capsule()
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ich bin hier")

        Button {
            openAnchorScanner()
        } label: {
            Label("QR-Code scannen", systemImage: "qrcode.viewfinder")
                .font(.footnote.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.a11yBrandGreenText)
                .padding(.horizontal, IndooroTokens.Spacing.value12px)
                .padding(.vertical, IndooroTokens.Spacing.value9px)
                .background(accent.opacity(0.11), in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("QR-Code scannen")
    }

    private var untrustedPositionBanner: some View {
        // Message and actions on separate rows: one row squeezes the text on small iPhones.
        VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
            HStack(alignment: .firstTextBaseline, spacing: IndooroTokens.Spacing.value10px) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.a11yWarningText)

                Text(navigationSession.navigationStatusMessage ?? "Position ungenau")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: IndooroTokens.Spacing.value16px) { positionBannerActions }
                VStack(alignment: .leading, spacing: 0) { positionBannerActions }
            }
        }
        .padding(.horizontal, IndooroTokens.Spacing.value14px)
        .padding(.top, IndooroTokens.Spacing.value10px)
        .padding(.bottom, IndooroTokens.Spacing.value2px)
        .background(MapFloatingSurface())
        .accessibilityIdentifier("positionBanner")
    }

    @ViewBuilder
    private var positionBannerActions: some View {
        Button("QR-Code scannen") {
            openAnchorScanner()
        }
        .font(.footnote.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .buttonStyle(.plain)
        .foregroundStyle(Color.a11yBrandGreenText)
        .frame(minHeight: 44)
        .contentShape(Rectangle())

        Button("Position setzen") {
            nextTapSetsPosition = true
        }
        .font(.footnote.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .buttonStyle(.plain)
        .foregroundStyle(Color.a11yBrandGreenText)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var searchBarCard: some View {
        HStack(spacing: IndooroTokens.Spacing.value12px) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.a11ySecondaryText)

            TextField("Produkt suchen", text: $searchText,
                      prompt: Text("Produkt suchen").foregroundColor(Color.a11ySecondaryText))
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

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

            Image(systemName: "viewfinder")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.a11ySecondaryText)
        }
        .padding(.horizontal, IndooroTokens.Spacing.value16px)
        .padding(.vertical, IndooroTokens.Spacing.value13px)
        .background(MapFloatingSurface())
    }

    private var searchResultsCard: some View {
        ScrollView {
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
                        onAddToList: { onAddToList(product) }
                    )
                }
            }
            .padding(IndooroTokens.Spacing.value14px)
        }
        // minHeight: without it the card is squeezed below one row by the map layout and clips its text.
        .frame(minHeight: 170, maxHeight: 320)
        .background(MapFloatingSurface())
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
        .background(MapFloatingSurface())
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
            .padding(.horizontal, IndooroTokens.Spacing.value16px)
            .padding(.top, IndooroTokens.Spacing.value10px)
            .padding(.bottom, IndooroTokens.Spacing.value10px)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let target = targetProduct {
            targetNavigationCard(target)
                .padding(.horizontal, IndooroTokens.Spacing.value16px)
                .padding(.top, IndooroTokens.Spacing.value10px)
                .padding(.bottom, IndooroTokens.Spacing.value10px)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else {
            Color.clear
                .frame(height: 0)
        }
    }

    private func targetNavigationCard(_ target: Product) -> some View {
        let isAlreadyInList = shoppingListManager.containsProduct(target)
        let shelfDescriptor = ShelfLocationDescriptor.make(layoutCode: target.layoutCode, shelves: beaconManager.shelves)
        // While guidance runs the card drops the shelf lines (the guidance row repeats them) to leave room for the map.
        let isGuiding = targetGuidance.isActive(for: target)

        return VStack(alignment: .leading, spacing: isGuiding ? IndooroTokens.Spacing.value8px : IndooroTokens.Spacing.value12px) {
            HStack(alignment: .top, spacing: IndooroTokens.Spacing.value12px) {
                Image(systemName: "cart.circle.fill")
                    .font(.system(size: targetIconSize))
                    .foregroundStyle(.white, routeAccent)
                    .shadow(color: routeAccent.opacity(0.22), radius: 8, y: 4)

                VStack(alignment: .leading, spacing: IndooroTokens.Spacing.value4px) {
                    Text(target.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .lineLimit(2)

                    if isGuiding {
                        // Name and price only; shelf and route text sit in the guidance row below.
                    } else if let shelfDescriptor {
                        Text(shelfDescriptor.primary)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)

                        if let detail = shelfDescriptor.detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(Color.a11ySecondaryText)
                        }

                        #if DEBUG
                        Text(shelfDescriptor.debugCode)
                            .font(.caption2)
                            .foregroundStyle(Color.a11ySecondaryText)
                            .lineLimit(1)
                        #endif
                    } else {
                        Label(ShelfLocationDescriptor.notInTestAreaText, systemImage: "exclamationmark.triangle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.a11yWarningText)
                    }

                    Text(PriceText.format(target.price))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                }

                Spacer(minLength: 0)

                Button {
                    withAnimation {
                        targetProduct = nil
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.a11ySecondaryText)
                        .frame(width: 32, height: 32)
                        .background(Color.primary.opacity(0.05), in: Circle())
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ziel entfernen")
            }

            if targetGuidance.isActive(for: target) {
                targetGuidanceRow(target, shelfText: shelfDescriptor?.primary)
            }

            if !isGuiding, let routeOriginText {
                Text(routeOriginText)
                    .font(.caption)
                    .foregroundStyle(Color.a11ySecondaryText)
            }

            HStack(spacing: IndooroTokens.Spacing.value10px) {
                Button {
                    if targetGuidance.isActive(for: target) {
                        withAnimation { targetGuidance.end() }
                    } else {
                        startRouteToTarget(target)
                    }
                } label: {
                    Label(
                        targetGuidance.isActive(for: target) ? "Route beenden" : "Route starten",
                        systemImage: targetGuidance.isActive(for: target) ? "stop.circle.fill" : "location.north.circle.fill"
                    )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(shelfDescriptor == nil)
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .background(accent, in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value14px, style: .continuous))
                .shadow(color: accent.opacity(0.16), radius: 10, y: 5)

                if isAlreadyInList {
                    MapInfoPill(title: "Geplant", systemImage: "checkmark.circle.fill", tint: accent)
                } else {
                    Button {
                        onAddToList(target)
                    } label: {
                        Label("Einplanen", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, IndooroTokens.Spacing.value14px)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(accent)
                    .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: IndooroTokens.Radius.value14px, style: .continuous))
                }
            }
        }
        .padding(IndooroTokens.Spacing.value14px)
        .background(MapFloatingSurface(cornerRadius: IndooroTokens.Radius.value22px))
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

    private func showStoreOverview() {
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

private struct MapScreenBackground: View {
    let accent: Color

    var body: some View {
        ZStack {
            Color(uiColor: .systemBackground)

            LinearGradient(
                colors: [
                    Color(uiColor: .systemBackground),
                    accent.opacity(0.06),
                    Color(uiColor: .systemGroupedBackground)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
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

private struct MapPageHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private extension View {
    func readHeight(into binding: Binding<CGFloat>) -> some View {
        background(
            GeometryReader { geometry in
                Color.clear
                    .preference(key: MapPageHeightPreferenceKey.self, value: geometry.size.height)
            }
        )
        .onPreferenceChange(MapPageHeightPreferenceKey.self) { binding.wrappedValue = $0 }
    }
}
