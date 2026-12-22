import IndooroModels
import SwiftUI

/// Map tab: the floor fills the screen; header and position chip float at the top, the sheet of the product target
/// or of the running tour at the bottom.
struct StoreMapPage: View {
    let model: AppModel
    @ObservedObject private var storeContext: StoreContext
    @ObservedObject private var beaconManager: BeaconManager
    @ObservedObject private var navigationSession: NavigationSession
    @ObservedObject private var listManager: ShoppingListManager
    @ObservedObject private var sessionManager: ShoppingSessionManager

    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var mapScale: Double = 1.0
    @State private var showsSettings = false
    @State private var showsARRoute = false
    @State private var showsScanner = false
    @State private var showsSearch = false
    @State private var confirmsTourEnd = false
    @State private var nextTapSetsPosition = false
    /// The map centres the floor between the floating controls.
    @State private var topHeight: CGFloat = 0
    @State private var bottomHeight: CGFloat = 0
    /// The „Tippen setzt Ziel“ hint shows for a few seconds after the map opens, then fades.
    @State private var showsTapHint = false
    @State private var tapHintToken = 0
    @State private var overviewRequest = 0
    @State private var isAwayFromOverview = false
    @MainActor private static var tapHintShown = false

    init(model: AppModel) {
        self.model = model
        storeContext = model.storeContext
        beaconManager = model.beaconManager
        navigationSession = model.navigationSession
        listManager = model.listManager
        sessionManager = model.sessionManager
    }

    private var snapshot: ShoppingRouteSnapshot? { sessionManager.snapshot }
    private var targetProduct: Product? { router.targetProduct }

    private var isRouteShown: Bool {
        guard snapshot == nil, let target = targetProduct else { return true }
        return router.targetGuidance.isActive(for: target)
    }

    var body: some View {
        GeometryReader { geo in
            let safeArea = geo.safeAreaInsets
            let width = max(220, geo.size.width + safeArea.leading + safeArea.trailing - 2 * Theme.Spacing.small)
            ZStack {
                MapView(
                    storeContext: storeContext,
                    beaconManager: beaconManager,
                    navigationSession: navigationSession,
                    pixelsPerMeter: Double(width) / max(1.0, storeContext.floor.width),
                    mapScale: $mapScale,
                    nextTapSetsPosition: $nextTapSetsPosition,
                    targetProduct: targetProduct,
                    shoppingStops: snapshot?.orderedStops ?? [],
                    firstStopNumber: snapshot?.currentStopNumber ?? 1,
                    activeShoppingStopID: snapshot?.currentStop?.id,
                    showsShoppingSession: snapshot != nil,
                    showsRoute: isRouteShown,
                    topInset: safeArea.top + topHeight,
                    bottomInset: safeArea.bottom + bottomHeight,
                    showsDebugMapElements: showsDebugMapElements,
                    accessibilitySummary: accessibilitySummary,
                    overviewRequest: overviewRequest,
                    isAwayFromOverview: $isAwayFromOverview
                )
                .background(Theme.Colors.mapSurround)
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    topChrome
                        .zIndex(1)
                    Spacer(minLength: 0)
                    if !showsSearch {
                        // Something of the map stays visible above the sheet.
                        sheet(maxHeight: max(120, geo.size.height - topHeight - 150))
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bottomHeight = $0 }
                            .onDisappear { bottomHeight = 0 }
                    }
                }
            }
        }
        .onAppear {
            model.mapAppeared()
            showTapHintBriefly(onlyOnce: true)
        }
        .onChange(of: beaconManager.tapSetsTarget) { _, _ in showTapHintBriefly(onlyOnce: false) }
        .task(id: tapHintToken) {
            guard tapHintToken > 0 else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { showsTapHint = false }
        }
        .onChange(of: router.isStorePickerPresented) { _, _ in
            nextTapSetsPosition = false
            showsSearch = false
        }
        .onChange(of: sessionManager.activeListID) { _, _ in showsSearch = false }
        .fullScreenCover(isPresented: $showsARRoute) {
            ARRouteContainerView(beaconManager: beaconManager, navigationSession: navigationSession)
        }
        .alert("Einkauf beenden?", isPresented: $confirmsTourEnd) {
            Button("Beenden", role: .destructive) { model.stopTour() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Abgehakte Artikel bleiben abgehakt.")
        }
        // The dimmed map is inactive while settings is modal. Keep its map labels
        // out of the accessibility tree as well (run 46287261279 exposed both trees).
        .accessibilityHidden(showsSettings)
        .sheet(isPresented: $showsSettings) { settings }
        .modifier(AnchorScanning(model: model, storeContext: storeContext, isPresented: $showsScanner) {
            nextTapSetsPosition = false
        })
    }

    // MARK: Top

    private var topChrome: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            // The chip is part of the measured height, so the floor is never hidden behind it.
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                if showsSearch {
                    MapSearchPanel(model: model, search: model.mapSearch, listManager: listManager,
                                   floor: storeContext.floor) { showsSearch = false }
                        // The results lie above the keyboard; larger text would push them off small screens.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                } else {
                    header
                }
                if !showsSearch || beaconManager.position?.source == .simulated {
                    statusRow
                }
            }
            .padding(.horizontal, Theme.Spacing.medium)
            .padding(.top, 4)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                // Search results lie over the map and must not move it.
                if !showsSearch { topHeight = height }
            }
        }
    }

    /// At accessibility sizes the store name gets the full width and the round buttons move below it.
    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        return layout {
            HStack(spacing: 0) {
                if let snapshot, snapshot.isFinished {
                    // „Einkauf abschließen“ in the sheet ends the tour.
                    EmptyView()
                } else if snapshot != nil {
                    Button { confirmsTourEnd = true } label: {
                        Text("Beenden")
                            .font(Theme.Fonts.row)
                            .foregroundStyle(Theme.Colors.ink)
                            .padding(.horizontal, Theme.Spacing.margin)
                            .frame(minHeight: 48)
                            .floatingControlSurface(cornerRadius: 24)
                    }
                    .buttonStyle(.plain)
                } else {
                    MapStorePill(
                        name: storeContext.activeStore?.name ?? String(localized: "Markt wählen"),
                        notice: storeContext.layoutNotice
                    ) { model.openStorePicker() }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: Theme.Spacing.small) {
                MapRoundButton(systemImage: "slider.horizontal.3", label: "Einstellungen") { showsSettings = true }
                if snapshot == nil {
                    MapRoundButton(systemImage: "magnifyingglass", label: "Produkt suchen") { showsSearch = true }
                        .accessibilityIdentifier("mapSearchButton")
                }
            }
        }
    }

    /// The chip keeps its place in the view tree whatever the hint does, so its menu opens on the first tap.
    private var statusRow: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            HStack(alignment: .top, spacing: Theme.Spacing.small) {
                if nextTapSetsPosition {
                    MapTapHint(title: "Tippe auf deinen Standort") { nextTapSetsPosition = false }
                } else {
                    MapPositionChip(
                        position: beaconManager.position,
                        isTrusted: beaconManager.isPositionTrusted,
                        statusMessage: navigationSession.navigationStatusMessage,
                        onSetOnMap: { nextTapSetsPosition = true },
                        onScan: { showsScanner = true }
                    )
                }
                Spacer(minLength: 0)
                if isAwayFromOverview && !nextTapSetsPosition {
                    MapRoundButton(systemImage: "arrow.down.right.and.arrow.up.left", label: "Ganzen Markt zeigen") {
                        overviewRequest += 1
                    }
                    .accessibilityIdentifier("mapOverviewButton")
                }
            }
            // The hint explains tapping while nothing else is on screen.
            if showsTapHint && mapTapIsActive && !nextTapSetsPosition && snapshot == nil && targetProduct == nil {
                MapTapHint(title: beaconManager.tapSetsTarget ? "Tippen setzt Ziel" : "Tippen setzt Position")
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: showsTapHint)
    }

    // MARK: Bottom

    @ViewBuilder private func sheet(maxHeight: CGFloat) -> some View {
        if let snapshot {
            TourSheet(
                model: model, snapshot: snapshot, floor: storeContext.floor, distance: distanceText,
                arrivalSuggestion: navigationSession.arrivalSuggestion,
                lastLeftStop: sessionManager.lastLeftStop, maxHeight: maxHeight
            )
        } else if let target = targetProduct {
            TargetSheet(
                model: model, product: target, shelf: storeContext.floor.shelf(forLayoutCode: target.layoutCode),
                distance: distanceText, isRouteShown: router.targetGuidance.isActive(for: target),
                isInList: listManager.containsProduct(target), maxHeight: maxHeight
            )
            .onChange(of: router.targetGuidance.isActive(for: target)) { _, shown in
                guard shown, let area = storeContext.floor.shelf(forLayoutCode: target.layoutCode)?.productArea else { return }
                AccessibilityNotification.Announcement(
                    TargetGuidance.stopText(productName: target.name, shelfText: area)
                ).post()
            }
        }
    }

    // MARK: Settings

    private var settings: some View {
        SettingsSheet(
            trackingMode: Binding(get: { beaconManager.trackingMode }, set: { model.setTrackingMode($0) }),
            offersSimulation: offersSimulation,
            mapScale: $mapScale,
            tapSetsTarget: Binding(
                get: { beaconManager.tapSetsTarget },
                set: { beaconManager.tapSetsTarget = $0 }
            ),
            canShowAR: navigationSession.navigationRoute.pointCount >= 2,
            userPosition: beaconManager.userPosition,
            onShowAR: {
                showsSettings = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showsARRoute = true }
            },
            debugLogText: beaconManager.debugLogText,
            onClearDebugLog: { beaconManager.clearDebugLog() }
        )
        .presentationDetents([.large])
    }

    private var offersSimulation: Bool {
        #if DEBUG
        model.canSimulate
        #else
        false
        #endif
    }

    // MARK: Derived

    private var showsDebugMapElements: Bool { beaconManager.trackingMode == .debugNoBeacons }

    /// Whether a tap on the map does something (target, position); mirrors MapView's tap layer.
    private var mapTapIsActive: Bool {
        showsDebugMapElements || !beaconManager.tapSetsTarget || nextTapSetsPosition
    }

    /// Once per app run when the map opens, and again when the tap mode changes in the settings.
    private func showTapHintBriefly(onlyOnce: Bool) {
        guard mapTapIsActive, !(onlyOnce && Self.tapHintShown) else { return }
        Self.tapHintShown = true
        showsTapHint = true
        tapHintToken += 1
    }

    private var routeMeters: Double? {
        if navigationSession.remainingRoute.pointCount > 1 {
            return Double(navigationSession.remainingRouteLength)
        }
        guard let user = beaconManager.userPosition, let target = navigationSession.targetPosition else { return nil }
        return hypot(target.x - user.x, target.y - user.y)
    }

    private var distanceText: String? {
        routeMeters.map {
            RouteDistanceText.make(
                meters: $0, origin: navigationSession.routeOriginKind,
                isSimulated: beaconManager.position?.source == .simulated
            )
        }
    }

    /// VoiceOver summary of the map: target or current stop, distance, route start, position quality.
    private var accessibilitySummary: String {
        var target: String?
        if let product = targetProduct, snapshot == nil {
            target = AccessibilityText.productRowLabel(
                name: product.name, shelfText: storeContext.floor.shelf(forLayoutCode: product.layoutCode)?.productArea
            )
        } else if let stop = snapshot?.currentStop {
            target = storeContext.floor.area(of: stop)
        }
        var origin: String?
        if navigationSession.navigationRoute.pointCount >= 2 {
            switch navigationSession.routeOriginKind {
            case .position: origin = nil
            case .entrance: origin = String(localized: "Eingang")
            case .lastStop(let title): origin = title
            }
        }
        let summary = AccessibilityText.mapSummary(
            targetText: target,
            distanceMeters: target == nil ? nil : routeMeters,
            routeOrigin: origin,
            positionTrusted: beaconManager.isPositionTrusted
        )
        // The area names drawn on the map are not elements of their own, so the idle map reads them here.
        var areas: [String] = []
        for zone in MapZoneLabelLayout.zones(from: storeContext.floor.elements)
        where !zone.isLandmark && !areas.contains(zone.title) {
            areas.append(zone.title)
        }
        guard target == nil, !areas.isEmpty else { return summary }
        return summary + " " + String(localized: "Bereiche: \(areas.joined(separator: ", ")).")
    }
}
