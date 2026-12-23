import IndooroModels
import SwiftUI
import IndooroNavigation

struct MapView: View {
    @ObservedObject var storeContext: StoreContext
    @ObservedObject var beaconManager: BeaconManager
    @ObservedObject var navigationSession: NavigationSession
    let pixelsPerMeter: Double
    @Binding var mapScale: Double
    /// One-shot-Modus „Ich bin hier“: der naechste Tap setzt die Position und beendet den Modus.
    @Binding var nextTapSetsPosition: Bool
    let targetProduct: Product?
    let shoppingStops: [ShoppingStop]
    /// Number of the first stop, so that map and tour sheet count the same.
    var firstStopNumber = 1
    let activeShoppingStopID: String?
    let showsShoppingSession: Bool
    /// False for a searched product until „Weg zeigen“.
    var showsRoute = true
    /// Height covered by floating controls at the top (safe area included).
    let topInset: CGFloat
    /// Height covered at the bottom (tab bar plus bottom sheet); the floor is sized and centred above it.
    let bottomInset: CGFloat
    let showsDebugMapElements: Bool
    /// VoiceOver-Zusammenfassung der Karte (Ziel, Entfernung, Route, Positionsqualität).
    let accessibilitySummary: String
    /// Incremented by the "Ganzen Markt zeigen" button: animates the camera back to the whole-floor overview.
    var overviewRequest: Int = 0
    /// Set while the map is zoomed in or panned away from the overview (drives the overview button).
    @Binding var isAwayFromOverview: Bool

    #if DEBUG
    @ObservedObject private var recorder = NavigationRecorder.shared
    #endif

    private let maximumMapScale: CGFloat = 2.5
    /// Largest start size relative to "whole floor fits": keeps a very flat floor from starting at a
    /// few metres per screen.
    static let maximumStartZoom = 2.0

    private var floorScene: StoreFloorScene {
        let floor = storeContext.floor
        // No diagnosis setting exists yet and "Ohne Ortung" is the everyday mode, so grid and beacons need an
        // explicit opt-in (launch argument `-mapDiagnostics YES`).
        let showsDiagnostics = showsDebugMapElements && UserDefaults.standard.bool(forKey: "mapDiagnostics")
        return StoreFloorScene(
            floor: StoreFloor(
                elements: floor.elements,
                width: max(1.0, floor.width),
                height: max(1.0, floor.height)
            ),
            position: beaconManager.position,
            headingRadians: beaconManager.isUserHeadingReliable ? beaconManager.userHeadingRadians : nil,
            stops: shoppingStops,
            firstStopNumber: firstStopNumber,
            activeStopID: activeShoppingStopID,
            route: showsRoute ? navigationSession.remainingRoute.cgPoints : [],
            laterLegs: showsRoute ? navigationSession.laterLegs.map(\.cgPoints) : [],
            target: showsShoppingSession ? nil : navigationSession.targetPosition,
            targetShelfID: showsShoppingSession ? nil : targetProduct.flatMap { product in
                floor.elements.first { $0.matchesProductLayoutCode(product.layoutCode) }?.id
            },
            startsAtEntrance: startsAtEntrance,
            showsDiagnostics: showsDiagnostics,
            beacons: beaconManager.beacons
        )
    }

    private var startsAtEntrance: Bool {
        // A finished tour has no route, so no start either.
        if showsShoppingSession, activeShoppingStopID == nil { return false }
        if case .lastStop = navigationSession.routeOriginKind { return false }
        return true
    }

    /// Where the camera looks: during a tour the whole floor while it stays legible, otherwise the current leg;
    /// outside a tour the route to the target, or the whole floor (before „Weg zeigen“ it shows where the shelf is).
    /// `key` changes only when the subject changes, so walking along a route does not pull the map away.
    private func cameraFocus(
        route: [CGPoint], pixelsPerMeter: Double, floor: CGRect, free: CGSize, zoom: ClosedRange<CGFloat>
    ) -> MapCameraFocus {
        func content(_ rect: CGRect) -> CGRect {
            CGRect(
                x: floor.minX + rect.minX * pixelsPerMeter, y: floor.minY + rect.minY * pixelsPerMeter,
                width: rect.width * pixelsPerMeter, height: rect.height * pixelsPerMeter
            )
        }
        func point(_ point: CGPoint) -> CGRect { CGRect(origin: point, size: .zero) }
        let size = "\(Int(floor.width))x\(Int(floor.height))"
        let whole = MapCameraFocus(rect: floor, key: "floor \(size)", margin: .zero, floor: floor, zoom: zoom)
        if let stop = shoppingStops.first(where: { $0.id == activeShoppingStopID }) {
            let shelf = storeContext.floor.elements.first { $0.id == stop.shelfID }
            var leg = route.map(point) + [point(stop.mapPoint)]
            if let shelf { leg.append(MapZoneLabelLayout.rect(of: shelf)) }
            let floorSize = CGSize(width: storeContext.floor.width, height: storeContext.floor.height)
            let rect = MapCamera.tourRect(floor: floorSize, free: free, leg: leg)
            // Room for the label beside or below the shelf of the current stop.
            let label = shelf.flatMap(MapZoneLabelLayout.zoneTitle(for:)).map {
                MapZoneLabelLayout.textSize($0, fontSize: MapZoneLabelLayout.minimumFontSize).width + 8
            } ?? 48
            return MapCameraFocus(
                rect: content(rect), key: "stop \(stop.id) route=\(!route.isEmpty) \(size)",
                margin: rect.size == floorSize ? .zero
                    : CGSize(width: min(max(48, label), free.width / 4), height: min(48, free.height / 4)),
                floor: floor, zoom: zoom
            )
        }
        guard showsRoute, let target = navigationSession.targetPosition else { return whole }
        let rects = (route + [target]).map { content(point($0)) }
        return MapCameraFocus(
            rect: rects.dropFirst().reduce(rects[0]) { $0.union($1) },
            key: "target \(Int(target.x * 10)),\(Int(target.y * 10)) route=\(!route.isEmpty) \(size)",
            margin: CGSize(width: min(56, free.width / 4), height: min(56, free.height / 4)),
            floor: floor, zoom: zoom
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let scene = floorScene
            // The map fills the screen behind the floating controls; `topInset` and `bottomInset` mark the covered
            // parts. The floor is laid out once per screen width, so a sheet of another height only moves the
            // camera. The smallest zoom shows the whole floor; the map cannot be zoomed out beyond it.
            let visibleHeight = max(0, geometry.size.height - topInset - bottomInset)
            let mapMargin: CGFloat = IndooroTokens.Spacing.value8px
            let floorWidthMeters = scene.floor.width
            let floorHeightMeters = scene.floor.height
            let free = CGSize(
                width: max(80, geometry.size.width - 2 * mapMargin),
                height: max(40, visibleHeight - 2 * mapMargin)
            )
            let fittedPixelsPerMeter = Self.maximumStartZoom
                * Double(max(80, geometry.size.width - 2 * mapMargin)) / floorWidthMeters
            let contain = min(Double(free.width) / floorWidthMeters, Double(free.height) / floorHeightMeters)
            let cover = max(Double(free.width) / floorWidthMeters, Double(free.height) / floorHeightMeters)
            let overviewZoom = CGFloat(contain / fittedPixelsPerMeter)
            let startZoom = CGFloat(min(cover, contain * Self.maximumStartZoom) / fittedPixelsPerMeter)
            let mapWidth = CGFloat(floorWidthMeters * fittedPixelsPerMeter)
            let mapHeight = CGFloat(floorHeightMeters * fittedPixelsPerMeter)
            // Surface around the floor, so the map reaches every screen edge while panning.
            let surfacePadding = CGSize(width: geometry.size.width, height: geometry.size.height)
            let contentSize = CGSize(
                width: mapWidth + 2 * surfacePadding.width,
                height: mapHeight + 2 * surfacePadding.height
            )
            let floorRect = CGRect(
                x: surfacePadding.width, y: surfacePadding.height, width: mapWidth, height: mapHeight
            )
            let focus = cameraFocus(
                route: scene.route, pixelsPerMeter: fittedPixelsPerMeter, floor: floorRect, free: free,
                zoom: overviewZoom...max(overviewZoom, startZoom)
            )
            let allowsManualMapTap = showsDebugMapElements || !beaconManager.tapSetsTarget || nextTapSetsPosition

            ZoomableMapScrollView(
                    contentSize: contentSize,
                    obstruction: UIEdgeInsets(
                        top: topInset + mapMargin,
                        left: mapMargin,
                        bottom: bottomInset + mapMargin,
                        right: mapMargin
                    ),
                    focus: focus,
                    zoomScale: $mapScale,
                    minimumZoomScale: overviewZoom,
                    maximumZoomScale: max(maximumMapScale, overviewZoom),
                    overviewFocus: floorRect,
                    overviewRequest: overviewRequest,
                    isAwayFromOverview: $isAwayFromOverview,
                    onSingleTap: { location in
                        guard allowsManualMapTap else { return }
                        let xMeter = Double(location.x - surfacePadding.width) / fittedPixelsPerMeter
                        let yMeter = Double(location.y - surfacePadding.height) / fittedPixelsPerMeter
                        guard xMeter >= 0, yMeter >= 0, xMeter <= floorWidthMeters, yMeter <= floorHeightMeters else { return }
                        let point = CGPoint(x: xMeter, y: yMeter)
                        if nextTapSetsPosition {
                            beaconManager.setManualUserPosition(point)
                            nextTapSetsPosition = false
                        } else if beaconManager.tapSetsTarget {
                            navigationSession.setSingleTarget(point)
                        } else {
                            beaconManager.setManualUserPosition(point)
                        }
                    },
                    onLongPress: { location in
                        // DEBUG: a long press marks the true position for the navigation recorder.
                        #if DEBUG
                        let xMeter = Double(location.x - surfacePadding.width) / fittedPixelsPerMeter
                        let yMeter = Double(location.y - surfacePadding.height) / fittedPixelsPerMeter
                        guard allowsManualMapTap, xMeter >= 0, yMeter >= 0,
                              xMeter <= floorWidthMeters, yMeter <= floorHeightMeters else { return }
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        NavigationRecorder.shared.recordTruth(x: Float(xMeter), y: Float(yMeter))
                        #endif
                    }
                ) {
                    ZStack(alignment: .topLeading) {
                        Theme.Colors.mapSurround
                            .frame(width: contentSize.width, height: contentSize.height)
                            .accessibilityHidden(true)

                    ZStack(alignment: .topLeading) {
                        StoreFloorView(scene: scene, pixelsPerMeter: fittedPixelsPerMeter, zoomScale: mapScale)
                            .accessibilityHidden(true)

                        // Keep decorative map geometry hidden; expose the summary and each tour stop separately.
                        Color.clear
                            .frame(width: mapWidth, height: mapHeight)
                            .allowsHitTesting(false)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(accessibilitySummary)
                            .accessibilityIdentifier("mapSummary")
                            .accessibilityHint("Beschreibt Ziel, Entfernung und Positionsqualität")

                        ForEach(Array(shoppingStops.enumerated()), id: \.element.id) { index, stop in
                            Color.clear
                                .frame(width: 44, height: 44)
                                .position(
                                    x: CGFloat(stop.mapPoint.x * fittedPixelsPerMeter),
                                    y: CGFloat(stop.mapPoint.y * fittedPixelsPerMeter)
                                )
                                .allowsHitTesting(false)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(AccessibilityText.stopMarkerLabel(
                                    index: firstStopNumber + index, name: storeContext.floor.area(of: stop), isActive: false
                                ))
                                .accessibilityValue(stop.id == activeShoppingStopID ? "Aktuell, offen" : "Offen")
                                .accessibilityHint(Text("Artikel: \(stop.itemNamesPreview)"))
                        }
                    }
                    .frame(width: mapWidth, height: mapHeight)
                    #if DEBUG
                    .overlay(alignment: .topLeading) {
                        if recorder.isRecording {
                            MapCanvasStatusBadge(
                                title: "REC · \(recorder.truthCount) Marker",
                                systemImage: "record.circle",
                                tint: .red
                            )
                            .padding(IndooroTokens.Spacing.value12px)
                            .accessibilityIdentifier("recorderBadge")
                        }
                    }
                    #endif
                    .padding(.leading, surfacePadding.width)
                    .padding(.top, surfacePadding.height)
                    }
                    .frame(width: contentSize.width, height: contentSize.height, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .background(Theme.Colors.mapSurround)
                // The element ends where the sheet begins, so VoiceOver touch never finds the map over its buttons.
                .contentShape(.accessibility, Rectangle().size(
                    width: geometry.size.width, height: max(0, geometry.size.height - bottomInset)
                ))
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Marktkarte")
                .accessibilityValue(accessibilitySummary)
                .accessibilityIdentifier("storeMap")
        }
    }
}

private struct ZoomableMapScrollView<Content: View>: UIViewRepresentable {
    let contentSize: CGSize
    /// Edges covered by floating controls. Content is centred in the free area between them and can be
    /// scrolled out from under them, like the content of a maps app.
    let obstruction: UIEdgeInsets
    /// Area the camera moves to whenever its key changes (content coordinates at zoom 1).
    var focus: MapCameraFocus?
    @Binding var zoomScale: Double
    let minimumZoomScale: CGFloat
    let maximumZoomScale: CGFloat
    /// The whole floor (content coordinates at zoom 1): the overview shows exactly this rect.
    let overviewFocus: CGRect
    let overviewRequest: Int
    @Binding var isAwayFromOverview: Bool
    /// Single tap in content coordinates (zoom 1); fires only when no double tap follows.
    var onSingleTap: ((CGPoint) -> Void)?
    /// Long press (0.6 s) in content coordinates (zoom 1).
    var onLongPress: ((CGPoint) -> Void)?
    let content: Content

    init(
        contentSize: CGSize,
        obstruction: UIEdgeInsets = .zero,
        focus: MapCameraFocus? = nil,
        zoomScale: Binding<Double>,
        minimumZoomScale: CGFloat,
        maximumZoomScale: CGFloat,
        overviewFocus: CGRect,
        overviewRequest: Int,
        isAwayFromOverview: Binding<Bool>,
        onSingleTap: ((CGPoint) -> Void)? = nil,
        onLongPress: ((CGPoint) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.contentSize = contentSize
        self.obstruction = obstruction
        self.focus = focus
        _zoomScale = zoomScale
        self.minimumZoomScale = minimumZoomScale
        self.maximumZoomScale = maximumZoomScale
        self.overviewFocus = overviewFocus
        self.overviewRequest = overviewRequest
        _isAwayFromOverview = isAwayFromOverview
        self.onSingleTap = onSingleTap
        self.onLongPress = onLongPress
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(zoomScale: $zoomScale, isAway: $isAwayFromOverview)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = CenteringScrollView()
        scrollView.delegate = context.coordinator
        scrollView.backgroundColor = .clear
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bouncesZoom = true
        scrollView.alwaysBounceHorizontal = false
        scrollView.alwaysBounceVertical = false
        scrollView.delaysContentTouches = false
        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale

        let hostingController = UIHostingController(rootView: content)
        // The camera computes offsets in content coordinates; safe-area padding would shift the floor under the chrome.
        hostingController.safeAreaRegions = []
        hostingController.view.backgroundColor = .clear
        hostingController.view.frame = CGRect(origin: .zero, size: contentSize)
        scrollView.addSubview(hostingController.view)
        scrollView.contentSize = contentSize

        scrollView.onResize = { [weak coordinator = context.coordinator] view in
            coordinator?.centerContent(in: view)
            coordinator?.refit(in: view, animated: false)
        }
        context.coordinator.hostingController = hostingController
        context.coordinator.contentSize = contentSize
        context.coordinator.obstruction = obstruction
        context.coordinator.focus = focus
        context.coordinator.overviewRect = overviewFocus
        context.coordinator.lastOverviewRequest = overviewRequest
        context.coordinator.lastSyncedZoom = zoomScale
        scrollView.setZoomScale(clampedZoomScale, animated: false)
        context.coordinator.centerContent(in: scrollView)

        let doubleTap = UITapGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:))
        )
        doubleTap.numberOfTapsRequired = 2
        // The single tap layer inside the map ("Ich bin hier", set target) keeps working.
        doubleTap.cancelsTouchesInView = false
        scrollView.addGestureRecognizer(doubleTap)

        // The single tap waits for the double tap to fail, so a double tap never sets a target or position.
        let singleTap = UITapGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:))
        )
        singleTap.cancelsTouchesInView = false
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(singleTap)
        context.coordinator.onSingleTap = onSingleTap

        // UIKit recognizers only: a SwiftUI gesture inside the hosted content blocks these taps.
        let longPress = UILongPressGestureRecognizer(
            target: context.coordinator, action: #selector(Coordinator.handleLongPress(_:))
        )
        longPress.minimumPressDuration = 0.6
        longPress.cancelsTouchesInView = false
        scrollView.addGestureRecognizer(longPress)
        context.coordinator.onLongPress = onLongPress

        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.zoomScale = $zoomScale
        context.coordinator.isAway = $isAwayFromOverview
        context.coordinator.overviewRect = overviewFocus
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onLongPress = onLongPress

        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale

        var contentSizeChanged = false
        if !scrollView.isZooming && !scrollView.isDragging && !scrollView.isDecelerating {
            context.coordinator.hostingController?.rootView = content

            if context.coordinator.contentSize != contentSize, let hosted = context.coordinator.hostingController?.view {
                // The hosted view carries the zoom transform, so its frame must not be set directly:
                // resize its bounds and keep it at the scaled origin, as the scroll view expects.
                let zoom = scrollView.zoomScale
                hosted.bounds = CGRect(origin: .zero, size: contentSize)
                hosted.center = CGPoint(x: contentSize.width * zoom / 2, y: contentSize.height * zoom / 2)
                scrollView.contentSize = CGSize(width: contentSize.width * zoom, height: contentSize.height * zoom)
                context.coordinator.contentSize = contentSize
                contentSizeChanged = true
            }
        }

        // Follow the binding only when someone else changed it (the zoom slider in the settings).
        // The scroll view's own zoom reaches the binding late, and must not be reset to the old value.
        if abs(zoomScale - context.coordinator.lastSyncedZoom) > 0.001 {
            context.coordinator.lastSyncedZoom = zoomScale
            let targetZoomScale = clampedZoomScale
            if abs(scrollView.zoomScale - targetZoomScale) > 0.001, !scrollView.isZooming {
                scrollView.setZoomScale(targetZoomScale, animated: false)
            }
        }

        let obstructionChanged = context.coordinator.obstruction != obstruction
        let focusChanged = context.coordinator.focus?.key != focus?.key
        context.coordinator.obstruction = obstruction
        context.coordinator.focus = focus
        if focusChanged { context.coordinator.userView = .none }
        let isIdle = !scrollView.isDragging && !scrollView.isDecelerating && !scrollView.isZooming
        if isIdle, focusChanged || obstructionChanged || contentSizeChanged, scrollView.bounds.width > 0 {
            // New subject (product, route, tour stop) or a panel of another height: fit again, unless the shopper
            // moved the map. The overview stays the overview.
            context.coordinator.refit(in: scrollView, animated: !contentSizeChanged)
        } else {
            context.coordinator.centerContent(in: scrollView)
        }
        if context.coordinator.lastOverviewRequest != overviewRequest {
            context.coordinator.lastOverviewRequest = overviewRequest
            context.coordinator.userView = .overview
            if scrollView.bounds.width > 0 {
                context.coordinator.showOverview(in: scrollView, animated: true)
            }
        }
    }

    private var clampedZoomScale: CGFloat {
        min(maximumZoomScale, max(minimumZoomScale, CGFloat(zoomScale)))
    }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        nonisolated deinit {}

        var zoomScale: Binding<Double>
        var hostingController: UIHostingController<Content>?
        var contentSize: CGSize = .zero
        var obstruction: UIEdgeInsets = .zero
        var focus: MapCameraFocus?
        var isAway: Binding<Bool>
        var overviewRect: CGRect = .zero
        var lastOverviewRequest = 0
        /// What the shopper chose since the subject last changed; `.none`: the camera follows the focus.
        enum UserView { case none, overview, moved }
        var userView = UserView.none
        var onSingleTap: ((CGPoint) -> Void)?
        var onLongPress: ((CGPoint) -> Void)?

        @objc func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let hosted = hostingController?.view else { return }
            onLongPress?(recognizer.location(in: hosted))
        }
        /// Last zoom this coordinator wrote to or read from the binding.
        var lastSyncedZoom: Double = 1

        /// Reports a single tap in content coordinates (zoom 1).
        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            guard let hosted = hostingController?.view else { return }
            onSingleTap?(recognizer.location(in: hosted))
        }

        init(zoomScale: Binding<Double>, isAway: Binding<Bool>) {
            self.zoomScale = zoomScale
            self.isAway = isAway
        }

        /// Animates to the whole-floor overview (the floor centred in the free area).
        func showOverview(in scrollView: UIScrollView, animated: Bool) {
            guard overviewRect.width > 0 else { return }
            let overview = MapCameraFocus(
                rect: overviewRect, key: "overview", margin: .zero, floor: overviewRect,
                zoom: scrollView.minimumZoomScale...scrollView.minimumZoomScale
            )
            applyFocus(in: scrollView, animated: animated, focusOverride: overview)
        }

        func refit(in scrollView: UIScrollView, animated: Bool) {
            switch userView {
            case .none: applyFocus(in: scrollView, animated: animated)
            case .overview: showOverview(in: scrollView, animated: animated)
            case .moved: centerContent(in: scrollView)
            }
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            userView = .moved
        }

        func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
            if scrollView.pinchGestureRecognizer?.state == .began { userView = .moved }
        }

        /// True when the map is zoomed in (more than 5 % above the overview) or the floor is panned off centre.
        func updateAwayState(_ scrollView: UIScrollView) {
            guard overviewRect.width > 0, scrollView.bounds.width > 0 else { return }
            let freeWidth = scrollView.bounds.width - obstruction.left - obstruction.right
            let freeHeight = scrollView.bounds.height - obstruction.top - obstruction.bottom
            let zoom = scrollView.zoomScale
            let overviewZoom = scrollView.minimumZoomScale
            let visibleCenter = CGPoint(
                x: scrollView.contentOffset.x + obstruction.left + freeWidth / 2,
                y: scrollView.contentOffset.y + obstruction.top + freeHeight / 2
            )
            let floorCenter = CGPoint(x: overviewRect.midX * zoom, y: overviewRect.midY * zoom)
            let tolerance = max(24, min(freeWidth, freeHeight) * 0.08)
            let away = zoom > overviewZoom * 1.05
                || abs(visibleCenter.x - floorCenter.x) > tolerance
                || abs(visibleCenter.y - floorCenter.y) > tolerance
            if away != isAway.wrappedValue {
                let binding = isAway
                DispatchQueue.main.async { binding.wrappedValue = away }
            }
        }

        /// Double tap: zoom in around the tapped point; when already clearly zoomed in, back to the overview.
        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView = recognizer.view as? UIScrollView,
                  let hosted = hostingController?.view else { return }
            let zoom = scrollView.zoomScale
            if zoom > scrollView.minimumZoomScale * 1.5 {
                userView = .overview
                showOverview(in: scrollView, animated: true)
                return
            }
            let target = min(scrollView.maximumZoomScale, max(1, zoom * 2))
            guard target > zoom * 1.01 else { return }
            userView = .moved
            // Centre the tapped point in the free area, but keep the floor edge at the screen edge:
            // a tap near a corner must not pull empty surface into view.
            let point = recognizer.location(in: hosted)
            let freeWidth = scrollView.bounds.width - obstruction.left - obstruction.right
            let freeHeight = scrollView.bounds.height - obstruction.top - obstruction.bottom
            let halfWidth = freeWidth / (2 * target), halfHeight = freeHeight / (2 * target)
            var center = point
            center.x = overviewRect.width > 2 * halfWidth
                ? min(overviewRect.maxX - halfWidth, max(overviewRect.minX + halfWidth, point.x)) : overviewRect.midX
            center.y = overviewRect.height > 2 * halfHeight
                ? min(overviewRect.maxY - halfHeight, max(overviewRect.minY + halfHeight, point.y)) : overviewRect.midY
            // `zoom(to:)` fits the rectangle into the bounds minus the content inset, which is the free area.
            scrollView.zoom(
                to: CGRect(
                    x: center.x - halfWidth, y: center.y - halfHeight, width: 2 * halfWidth, height: 2 * halfHeight
                ),
                animated: true
            )
        }

        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
            if !decelerate { updateAwayState(scrollView) }
        }

        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
            updateAwayState(scrollView)
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            updateAwayState(scrollView)
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hostingController?.view
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            centerContent(in: scrollView)
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            lastSyncedZoom = Double(scale)
            zoomScale.wrappedValue = Double(scale)
            centerContent(in: scrollView)
            updateAwayState(scrollView)
        }

        func centerContent(in scrollView: UIScrollView) {
            guard let hostedView = hostingController?.view else { return }

            let freeWidth = scrollView.bounds.width - obstruction.left - obstruction.right
            let freeHeight = scrollView.bounds.height - obstruction.top - obstruction.bottom
            let horizontalInset = max(0, (freeWidth - hostedView.frame.width) / 2)
            let verticalInset = max(0, (freeHeight - hostedView.frame.height) / 2)
            let insets = UIEdgeInsets(
                top: obstruction.top + verticalInset,
                left: obstruction.left + horizontalInset,
                bottom: obstruction.bottom + verticalInset,
                right: obstruction.right + horizontalInset
            )
            if scrollView.contentInset != insets {
                scrollView.contentInset = insets
            }
        }

        /// Zooms and centres the focus area in the free area (`MapCamera.pose`). Everything, insets included,
        /// moves inside one animation, so a sheet of another height does not make the floor jump.
        func applyFocus(in scrollView: UIScrollView, animated: Bool, focusOverride: MapCameraFocus? = nil) {
            guard let focus = focusOverride ?? focus, scrollView.bounds.width > 0 else { return }
            let free = CGSize(
                width: scrollView.bounds.width - obstruction.left - obstruction.right,
                height: scrollView.bounds.height - obstruction.top - obstruction.bottom
            )
            guard free.width > 0, free.height > 0 else { return }
            let pose = MapCamera.pose(
                rect: focus.rect, floor: focus.floor, free: free, margin: focus.margin, zoom: focus.zoom
            )
            let zoom = pose.zoom

            let change = {
                if abs(scrollView.zoomScale - zoom) > 0.001 { scrollView.setZoomScale(zoom, animated: false) }
                self.centerContent(in: scrollView)
                scrollView.contentOffset = CGPoint(
                    x: pose.center.x * zoom - self.obstruction.left - free.width / 2,
                    y: pose.center.y * zoom - self.obstruction.top - free.height / 2
                )
            }
            if animated {
                UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut, .allowUserInteraction], animations: change)
            } else {
                change()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.45 : 0.05)) { [weak self, weak scrollView] in
                if let scrollView { self?.updateAwayState(scrollView) }
            }
            if abs(Double(zoom) - zoomScale.wrappedValue) > 0.001 {
                let binding = zoomScale
                lastSyncedZoom = Double(zoom)
                DispatchQueue.main.async { binding.wrappedValue = Double(zoom) }
            }
        }
    }
}

/// The first `centerContent` call runs before the view has a size; repeat it whenever the size changes.
private final class CenteringScrollView: UIScrollView {
    var onResize: ((UIScrollView) -> Void)?
    private var lastSize = CGSize.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != lastSize else { return }
        lastSize = bounds.size
        onResize?(self)
    }
}

private struct MapCanvasStatusBadge: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: IndooroTokens.Spacing.value8px) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, IndooroTokens.Spacing.value12px)
        .padding(.vertical, IndooroTokens.Spacing.value10px)
        .background(Color(uiColor: .systemBackground).opacity(0.92), in: Capsule())
        .overlay(
            Capsule()
                .stroke(tint.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.05), radius: 10, y: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

/// What the map camera shows: an area of the floor in content coordinates (zoom 1) and a key that changes with
/// the subject.
struct MapCameraFocus: Equatable {
    let rect: CGRect
    let key: String
    /// Screen points kept free around `rect`.
    let margin: CGSize
    let floor: CGRect
    /// The camera fits `rect` with a zoom inside this range.
    let zoom: ClosedRange<CGFloat>
}

/// Pure camera calculation.
nonisolated enum MapCamera {
    /// Below this the whole floor is too small to read between chip and sheet.
    static let minimumPointsPerMeter: CGFloat = 8

    /// What a tour looks at, in metres: the whole floor while it is legible in `free`, otherwise the current leg
    /// (origin, route, stop and its shelf).
    static func tourRect(floor: CGSize, free: CGSize, leg: [CGRect]) -> CGRect {
        let whole = CGRect(origin: .zero, size: floor)
        guard min(free.width / floor.width, free.height / floor.height) < minimumPointsPerMeter,
              let first = leg.first else { return whole }
        return leg.dropFirst().reduce(first) { $0.union($1) }.intersection(whole)
    }

    /// Zoom and centre (content coordinates) that show `rect` in `free` with `margin` around it. The view stays on
    /// the floor where the floor is larger than the free area, and centres it where it is smaller.
    static func pose(
        rect: CGRect, floor: CGRect, free: CGSize, margin: CGSize, zoom range: ClosedRange<CGFloat>
    ) -> (zoom: CGFloat, center: CGPoint) {
        let fit = min(
            max(1, free.width - 2 * margin.width) / max(1, rect.width),
            max(1, free.height - 2 * margin.height) / max(1, rect.height)
        )
        let zoom = min(range.upperBound, max(range.lowerBound, fit))
        func clamped(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat, _ visible: CGFloat) -> CGFloat {
            // A slack for markers and flag at the floor's edge.
            let slack = 12 / zoom
            let minimum = low - slack + visible / 2, maximum = high + slack - visible / 2
            return high - low <= visible || minimum > maximum ? (low + high) / 2 : min(maximum, max(minimum, value))
        }
        return (zoom, CGPoint(
            x: clamped(rect.midX, floor.minX, floor.maxX, free.width / zoom),
            y: clamped(rect.midY, floor.minY, floor.maxY, free.height / zoom)
        ))
    }
}
