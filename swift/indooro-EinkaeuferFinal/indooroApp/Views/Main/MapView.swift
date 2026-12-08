import IndooroModels
import SwiftUI
import IndooroNavigation

struct MapView: View {
    @ObservedObject var beaconManager: BeaconManager
    @ObservedObject var navigationSession: NavigationSession
    let pixelsPerMeter: Double
    @Binding var mapScale: Double
    /// One-shot-Modus „Ich bin hier“: der naechste Tap setzt die Position und beendet den Modus.
    @Binding var nextTapSetsPosition: Bool
    let targetProduct: Product?
    let shoppingStops: [ShoppingStop]
    let activeShoppingStopID: String?
    let showsShoppingSession: Bool
    /// Height covered by floating controls at the top (safe area included).
    let topInset: CGFloat
    /// Height covered at the bottom right now (tab bar plus bottom panel); the floor is centred above it.
    let bottomInset: CGFloat
    /// Bottom height used to size the floor. Smaller than `bottomInset` while a panel is open, so opening
    /// or expanding the panel moves the floor instead of shrinking it.
    var fitBottomInset: CGFloat = 0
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

    private let routeAccent = Color(red: 0.15, green: 0.57, blue: 0.88)
    private let maximumMapScale: CGFloat = 2.5
    /// Largest start size relative to "whole floor fits": keeps a very flat floor from starting at a
    /// few metres per screen.
    static let maximumStartZoom = 2.0

    /// Where the camera looks: the route (start to goal) when there is one, otherwise the target,
    /// the current tour stop, or the whole floor (also when the own position is known). `key` changes only when
    /// the subject changes, so walking along a route does not pull the map away from the user's pan.
    private func cameraFocus(routePoints: [CGPoint], pixelsPerMeter: Double, floorSize: CGSize, padding: CGSize) -> MapCameraFocus {
        let floorRect = CGRect(x: padding.width, y: padding.height, width: floorSize.width, height: floorSize.height)
        let scaled: (CGPoint) -> CGPoint = {
            CGPoint(x: $0.x * pixelsPerMeter + padding.width, y: $0.y * pixelsPerMeter + padding.height)
        }
        var points: [CGPoint] = routePoints.map {
            CGPoint(x: $0.x + padding.width, y: $0.y + padding.height)
        }
        var subject = "floor"
        if let target = navigationSession.targetPosition {
            points.append(scaled(target))
            subject = "target \(Int(target.x * 10)),\(Int(target.y * 10))"
        } else if let stop = shoppingStops.first(where: { $0.id == activeShoppingStopID }) {
            points.append(scaled(stop.mapPoint))
            subject = "stop \(stop.id)"
        }
        guard !points.isEmpty else {
            return MapCameraFocus(
                rect: floorRect,
                key: "floor",
                fitsWholeRect: true,
                fitMargin: 0,
                bounds: floorRect
            )
        }
        let xs = points.map(\.x), ys = points.map(\.y)
        let rect = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        return MapCameraFocus(
            rect: rect,
            key: "\(subject) route=\(!routePoints.isEmpty) \(Int(floorSize.width))",
            fitsWholeRect: !routePoints.isEmpty,
            bounds: floorRect
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let displayUserPosition = beaconManager.userPosition ?? beaconManager.rawUserPosition
            // The map fills the screen behind the floating controls. `topInset` and `bottomInset` mark the
            // parts covered by them. The floor is drawn large enough to fill the height of the free band
            // (a landscape floor on a portrait phone overflows sideways), at most `maximumStartZoom` times the
            // size at which it fits completely, so text stays sharp when zooming in. The map starts at the
            // overview zoom (whole floor visible) and cannot be zoomed out beyond it.
            let visibleHeight = max(0, geometry.size.height - topInset - fitBottomInset)
            let mapMargin: CGFloat = IndooroTokens.Spacing.value8px
            let floorWidthMeters = max(1.0, beaconManager.gridWidth)
            let floorHeightMeters = max(1.0, beaconManager.gridHeight)
            let freeWidth = max(80, geometry.size.width - 2 * mapMargin)
            let freeHeight = max(80, visibleHeight - 2 * mapMargin)
            let containPixelsPerMeter = min(Double(freeWidth) / floorWidthMeters, Double(freeHeight) / floorHeightMeters)
            let coverPixelsPerMeter = max(Double(freeWidth) / floorWidthMeters, Double(freeHeight) / floorHeightMeters)
            let fittedPixelsPerMeter = min(coverPixelsPerMeter, containPixelsPerMeter * Self.maximumStartZoom)
            let overviewZoom = CGFloat(containPixelsPerMeter / fittedPixelsPerMeter)
            let mapWidth = CGFloat(floorWidthMeters * fittedPixelsPerMeter)
            let mapHeight = CGFloat(floorHeightMeters * fittedPixelsPerMeter)
            // Grid surface around the floor, so the map reaches every screen edge while panning.
            let surfacePadding = CGSize(width: geometry.size.width, height: geometry.size.height)
            let contentSize = CGSize(
                width: mapWidth + 2 * surfacePadding.width,
                height: mapHeight + 2 * surfacePadding.height
            )
            let routePoints = navigationSession.remainingRoute.cgPoints.map {
                CGPoint(x: $0.x * fittedPixelsPerMeter, y: $0.y * fittedPixelsPerMeter)
            }
            let focus = cameraFocus(
                routePoints: routePoints,
                pixelsPerMeter: fittedPixelsPerMeter,
                floorSize: CGSize(width: mapWidth, height: mapHeight),
                padding: surfacePadding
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
                    overviewFocus: CGRect(
                        x: surfacePadding.width, y: surfacePadding.height, width: mapWidth, height: mapHeight
                    ),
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
                        SurfaceGrid(
                            step: fittedPixelsPerMeter,
                            origin: CGPoint(x: surfacePadding.width, y: surfacePadding.height)
                        )
                        .frame(width: contentSize.width, height: contentSize.height)
                        .accessibilityHidden(true)

                    ZStack(alignment: .topLeading) {
                        ZStack(alignment: .topLeading) {
                            StoreMapCanvas(width: mapWidth, height: mapHeight)

                            GridLines(
                                step: fittedPixelsPerMeter,
                                width: mapWidth,
                                height: mapHeight,
                                gridCountX: Int(beaconManager.gridWidth),
                                gridCountY: Int(beaconManager.gridHeight),
                                showsDebugStyle: showsDebugMapElements
                            )
                            // Same shape as the map card, so no grid line sticks out at the rounded corners.
                            .frame(width: mapWidth, height: mapHeight)
                            .clipShape(RoundedRectangle(cornerRadius: IndooroTokens.Radius.value22px, style: .continuous))

                            if !routePoints.isEmpty {
                                RouteLineView(points: routePoints, accent: routeAccent)
                                    .zIndex(80)
                            }

                            // QR-Anker sind keine Regale und werden nicht als solche gezeichnet.
                            ForEach(beaconManager.shelves.filter { !$0.isAnchor }) { element in
                                ShelfView(element: element, pixelsPerMeter: fittedPixelsPerMeter, showsTitle: false)
                            }

                            // One label per zone at a constant on-screen size, instead of a title on every tile.
                            MapZoneLabelLayer(
                                elements: beaconManager.shelves,
                                pixelsPerMeter: fittedPixelsPerMeter,
                                zoomScale: mapScale,
                                floorSize: CGSize(width: floorWidthMeters, height: floorHeightMeters)
                            )
                            .frame(width: mapWidth, height: mapHeight, alignment: .topLeading)
                            .zIndex(60)

                            if !showsShoppingSession, let targetPosition = navigationSession.targetPosition {
                                TargetMapMarker()
                                    .position(
                                        x: CGFloat(targetPosition.x * fittedPixelsPerMeter),
                                        y: CGFloat(targetPosition.y * fittedPixelsPerMeter)
                                    )
                                    .zIndex(110)
                            }

                            if !shoppingStops.isEmpty {
                                ForEach(Array(shoppingStops.enumerated()), id: \.element.id) { index, stop in
                                    ShoppingStopMarker(
                                        index: index + 1,
                                        isActive: stop.id == activeShoppingStopID
                                    )
                                    .position(
                                        x: CGFloat(stop.mapPoint.x * fittedPixelsPerMeter),
                                        y: CGFloat(stop.mapPoint.y * fittedPixelsPerMeter)
                                    )
                                    .zIndex(stop.id == activeShoppingStopID ? 120 : 96)
                                }
                            }

                            if showsDebugMapElements {
                                ForEach(beaconManager.beacons) { beacon in
                                    BeaconMapItem(beacon: beacon, pixelsPerMeter: fittedPixelsPerMeter)
                                        .position(
                                            x: CGFloat(beacon.positionX * fittedPixelsPerMeter),
                                            y: CGFloat(beacon.positionY * fittedPixelsPerMeter)
                                        )
                                }

                                ForEach(beaconManager.shelves.filter(\.isAnchor)) { anchor in
                                    Label(anchor.anchorId ?? "?", systemImage: "qrcode")
                                        .font(.caption2.weight(.bold))
                                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                        .padding(.horizontal, IndooroTokens.Spacing.value6px)
                                        .padding(.vertical, IndooroTokens.Spacing.value3px)
                                        .background(.thinMaterial, in: Capsule())
                                        .position(
                                            x: CGFloat((anchor.x + (anchor.width ?? 1) / 2) * fittedPixelsPerMeter),
                                            y: CGFloat((anchor.y + (anchor.height ?? 1) / 2) * fittedPixelsPerMeter)
                                        )
                                }
                            }

                            if let position = displayUserPosition {
                                UserLocationMarker(
                                    headingRadians: beaconManager.userHeadingRadians,
                                    isReliable: beaconManager.isUserHeadingReliable,
                                    isTrusted: beaconManager.isPositionTrusted,
                                    pixelsPerMeter: fittedPixelsPerMeter
                                )
                                .position(
                                    x: CGFloat(position.x * fittedPixelsPerMeter),
                                    y: CGFloat(position.y * fittedPixelsPerMeter)
                                )
                                .zIndex(130)
                                .animation(.linear(duration: StabilizedNavigationConfig.default.beacon.updateIntervalSeconds), value: position)
                                .animation(.easeInOut(duration: 0.16), value: beaconManager.userHeadingRadians)
                            }

                        }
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
                                    index: index + 1, name: stop.title, isActive: false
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
                .background(Color(uiColor: .systemBackground))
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
        hostingController.view.backgroundColor = .clear
        hostingController.view.frame = CGRect(origin: .zero, size: contentSize)
        scrollView.addSubview(hostingController.view)
        scrollView.contentSize = contentSize

        scrollView.onResize = { [weak coordinator = context.coordinator] view in
            coordinator?.centerContent(in: view)
            coordinator?.applyFocus(in: view, animated: false)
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
        context.coordinator.centerContent(in: scrollView)
        let isIdle = !scrollView.isDragging && !scrollView.isDecelerating && !scrollView.isZooming
        // A layout change alone (chip row, panel) must not undo the shopper's own zoom or pan of the overview.
        let keepsUserView = !focusChanged && isAwayFromOverview && (focus?.key.hasPrefix("floor") ?? false)
        if isIdle, focusChanged || obstructionChanged || contentSizeChanged, !keepsUserView, scrollView.bounds.width > 0 {
            // New subject (product, route, tour stop) or a panel opened or closed: move the camera.
            context.coordinator.applyFocus(in: scrollView, animated: !contentSizeChanged)
        }
        if context.coordinator.lastOverviewRequest != overviewRequest {
            context.coordinator.lastOverviewRequest = overviewRequest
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
                rect: overviewRect, key: "overview", fitsWholeRect: true, fitMargin: 0, bounds: overviewRect
            )
            applyFocus(in: scrollView, animated: animated, focusOverride: overview)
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
                showOverview(in: scrollView, animated: true)
                return
            }
            let target = min(scrollView.maximumZoomScale, max(1, zoom * 2))
            guard target > zoom * 1.01 else { return }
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

        /// Centres the focus area in the free area. A route is also zoomed so it fits completely
        /// (never below the minimum zoom, never above the start size), which keeps the route large.
        /// The whole-floor focus has no margin and fits exactly at the minimum (overview) zoom.
        func applyFocus(in scrollView: UIScrollView, animated: Bool, focusOverride: MapCameraFocus? = nil) {
            guard let focus = focusOverride ?? focus, scrollView.bounds.width > 0 else { return }
            let freeWidth = scrollView.bounds.width - obstruction.left - obstruction.right
            let freeHeight = scrollView.bounds.height - obstruction.top - obstruction.bottom
            guard freeWidth > 0, freeHeight > 0 else { return }

            var zoom = scrollView.zoomScale
            if focus.fitsWholeRect {
                let margin = focus.fitMargin
                let fitZoom = min(
                    freeWidth / max(1, focus.rect.width + 2 * margin),
                    freeHeight / max(1, focus.rect.height + 2 * margin)
                )
                zoom = min(max(1, scrollView.minimumZoomScale), max(scrollView.minimumZoomScale, fitZoom))
            }

            let change = {
                if abs(scrollView.zoomScale - zoom) > 0.001 {
                    scrollView.setZoomScale(zoom, animated: false)
                    self.centerContent(in: scrollView)
                }
                var center = CGPoint(x: focus.rect.midX * zoom, y: focus.rect.midY * zoom)
                if let bounds = focus.bounds {
                    let minX = bounds.minX * zoom + freeWidth / 2, maxX = bounds.maxX * zoom - freeWidth / 2
                    // A floor narrower than the free area stays centred instead of sliding to one side.
                    center.x = minX <= maxX ? min(maxX, max(minX, center.x)) : bounds.midX * zoom
                    let topGap = freeHeight * focus.verticalAnchor, bottomGap = freeHeight - topGap
                    let minY = bounds.minY * zoom + topGap, maxY = bounds.maxY * zoom - bottomGap
                    center.y = minY <= maxY
                        ? min(maxY, max(minY, center.y))
                        : bounds.midY * zoom + (focus.verticalAnchor - 0.5) * freeHeight
                }
                let inset = scrollView.contentInset
                let maxX = max(-inset.left, scrollView.contentSize.width - scrollView.bounds.width + inset.right)
                let maxY = max(-inset.top, scrollView.contentSize.height - scrollView.bounds.height + inset.bottom)
                let offset = CGPoint(
                    x: min(maxX, max(-inset.left, center.x - self.obstruction.left - freeWidth / 2)),
                    y: min(maxY, max(-inset.top, center.y - self.obstruction.top - freeHeight * focus.verticalAnchor))
                )
                scrollView.contentOffset = offset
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

private struct StoreMapCanvas: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: IndooroTokens.Radius.value22px, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [
                        Color(uiColor: .systemBackground),
                        Color(uiColor: .systemGroupedBackground).opacity(0.70),
                        Color(uiColor: .systemBackground)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: width, height: height)
            .overlay(
                RoundedRectangle(cornerRadius: IndooroTokens.Radius.value22px, style: .continuous)
                    .stroke(Color.primary.opacity(0.045), lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: IndooroTokens.Radius.value22px, style: .continuous)
                    .stroke(Color(uiColor: .systemBackground).opacity(0.72), lineWidth: 1)
                    .padding(IndooroTokens.Spacing.value4px)
            )
            .shadow(color: .black.opacity(0.07), radius: 20, y: 10)
    }
}

private struct RouteLineView: View {
    let points: [CGPoint]
    let accent: Color

    var body: some View {
        let path = smoothPath(points)

        ZStack {
            path
                .stroke(accent.opacity(0.18), style: StrokeStyle(lineWidth: 15, lineCap: .round, lineJoin: .round))

            path
                .stroke(
                    LinearGradient(
                        colors: [accent, accent.opacity(0.72)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)
                )

            path
                .stroke(IndooroTokens.Color.paletteHexFfffff.opacity(0.58), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: [1, 15]))

            if let first = points.first {
                Circle()
                    .fill(.white)
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(accent.opacity(0.30), lineWidth: 6))
                    .position(first)
            }

            if let last = points.last {
                Circle()
                    .fill(accent)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: accent.opacity(0.25), radius: 8, y: 4)
                    .position(last)
            }
        }
    }

    private func smoothPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }

        path.move(to: first)

        guard points.count > 1 else { return path }
        guard points.count > 2 else {
            path.addLine(to: points[1])
            return path
        }

        for index in 1..<points.count {
            let previousPoint = points[index - 1]
            let currentPoint = points[index]
            let midpoint = CGPoint(
                x: (previousPoint.x + currentPoint.x) / 2,
                y: (previousPoint.y + currentPoint.y) / 2
            )

            if index == 1 {
                path.addLine(to: midpoint)
            } else {
                path.addQuadCurve(to: midpoint, control: previousPoint)
            }
        }

        if let last = points.last {
            path.addLine(to: last)
        }

        return path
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

/// What the map camera shows: an area in content coordinates (zoom 1) and a key that changes with
/// the subject. `fitsWholeRect` zooms out until the whole area (a route) is visible.
struct MapCameraFocus: Equatable {
    let rect: CGRect
    let key: String
    let fitsWholeRect: Bool
    /// Gap kept around the rect when it is fitted (content points at zoom 1).
    var fitMargin: CGFloat = 56
    /// Where the rect's centre lands in the free area, from its top (0) to its bottom (1).
    var verticalAnchor: CGFloat = 0.5
    /// The floor: the camera keeps it filling the free area where it is large enough,
    /// so a point at the floor's edge does not leave half the screen empty.
    var bounds: CGRect?
}

/// Light grid on the whole map surface around the floor, aligned to the floor's metre grid.
private struct SurfaceGrid: View {
    let step: Double
    let origin: CGPoint

    var body: some View {
        Canvas { context, size in
            guard step >= 4 else { return }
            let majorStep = CGFloat(step * 4)
            var path = Path()
            var x = origin.x.truncatingRemainder(dividingBy: majorStep)
            while x <= size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += majorStep
            }
            var y = origin.y.truncatingRemainder(dividingBy: majorStep)
            while y <= size.height {
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
                y += majorStep
            }
            context.stroke(path, with: .color(.primary.opacity(0.06)), lineWidth: 0.8)
        }
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.55))
    }
}
