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

    #if DEBUG
    /// Waehrend eines langen Drucks (Wahrheitsmarkierung) wird der folgende Tap ignoriert.
    @State private var truthPressActive = false
    @ObservedObject private var recorder = NavigationRecorder.shared
    #endif

    private let routeAccent = Color(red: 0.15, green: 0.57, blue: 0.88)
    private let minimumMapScale: CGFloat = 0.65
    private let maximumMapScale: CGFloat = 2.5

    var body: some View {
        GeometryReader { geometry in
            let displayUserPosition = beaconManager.userPosition ?? beaconManager.rawUserPosition
            // The map fills the screen behind the floating controls. `topInset` and `bottomInset` mark the
            // parts covered by them; the floor is fitted and centred in the band between, edge to edge.
            let visibleHeight = max(0, geometry.size.height - topInset - fitBottomInset)
            let mapMargin: CGFloat = IndooroTokens.Spacing.value8px
            let requestedMapWidth = max(1, CGFloat(beaconManager.gridWidth * pixelsPerMeter))
            let requestedMapHeight = max(1, CGFloat(beaconManager.gridHeight * pixelsPerMeter))
            let maxMapWidth = max(80, geometry.size.width - 2 * mapMargin)
            let maxMapHeight = max(80, visibleHeight - 2 * mapMargin)
            let widthScale = maxMapWidth / requestedMapWidth
            let heightScale = maxMapHeight / requestedMapHeight
            let fitScale = min(1.0, min(widthScale, heightScale))
            let fittedPixelsPerMeter = pixelsPerMeter * Double(fitScale)
            let mapWidth = CGFloat(beaconManager.gridWidth * fittedPixelsPerMeter)
            let mapHeight = CGFloat(beaconManager.gridHeight * fittedPixelsPerMeter)
            let routePoints = navigationSession.remainingRoute.cgPoints.map {
                CGPoint(x: $0.x * fittedPixelsPerMeter, y: $0.y * fittedPixelsPerMeter)
            }
            let allowsManualMapTap = showsDebugMapElements || !beaconManager.tapSetsTarget || nextTapSetsPosition

            ZoomableMapScrollView(
                    contentSize: CGSize(width: mapWidth, height: mapHeight),
                    obstruction: UIEdgeInsets(
                        top: topInset + mapMargin,
                        left: mapMargin,
                        bottom: bottomInset + mapMargin,
                        right: mapMargin
                    ),
                    zoomScale: $mapScale,
                    minimumZoomScale: minimumMapScale,
                    maximumZoomScale: maximumMapScale
                ) {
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
                                ShelfView(element: element, pixelsPerMeter: fittedPixelsPerMeter)
                            }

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

                            if allowsManualMapTap {
                                IndooroTokens.Color.paletteHexFfffff.opacity(0.001)
                                    .frame(width: mapWidth, height: mapHeight)
                                    .contentShape(Rectangle())
                                    .onTapGesture { location in
                                        #if DEBUG
                                        if truthPressActive { return }
                                        #endif
                                        let xMeter = Double(location.x) / fittedPixelsPerMeter
                                        let yMeter = Double(location.y) / fittedPixelsPerMeter
                                        let point = CGPoint(x: xMeter, y: yMeter)
                                        if nextTapSetsPosition {
                                            beaconManager.setManualUserPosition(point)
                                            nextTapSetsPosition = false
                                        } else if beaconManager.tapSetsTarget {
                                            navigationSession.setSingleTarget(point)
                                        } else {
                                            beaconManager.setManualUserPosition(point)
                                        }
                                    }
                                    #if DEBUG
                                    .simultaneousGesture(
                                        LongPressGesture(minimumDuration: 0.6)
                                            .sequenced(before: DragGesture(minimumDistance: 0))
                                            .onChanged { value in
                                                guard !truthPressActive,
                                                      case .second(true, let drag?) = value else { return }
                                                truthPressActive = true
                                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                                                NavigationRecorder.shared.recordTruth(
                                                    x: Float(drag.location.x / fittedPixelsPerMeter),
                                                    y: Float(drag.location.y / fittedPixelsPerMeter)
                                                )
                                            }
                                            .onEnded { _ in
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                                    truthPressActive = false
                                                }
                                            }
                                    )
                                    #endif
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
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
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
    @Binding var zoomScale: Double
    let minimumZoomScale: CGFloat
    let maximumZoomScale: CGFloat
    let content: Content

    init(
        contentSize: CGSize,
        obstruction: UIEdgeInsets = .zero,
        zoomScale: Binding<Double>,
        minimumZoomScale: CGFloat,
        maximumZoomScale: CGFloat,
        @ViewBuilder content: () -> Content
    ) {
        self.contentSize = contentSize
        self.obstruction = obstruction
        _zoomScale = zoomScale
        self.minimumZoomScale = minimumZoomScale
        self.maximumZoomScale = maximumZoomScale
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(zoomScale: $zoomScale)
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
            coordinator?.resetOffset(in: view)
        }
        context.coordinator.hostingController = hostingController
        context.coordinator.contentSize = contentSize
        context.coordinator.obstruction = obstruction
        scrollView.setZoomScale(clampedZoomScale, animated: false)
        context.coordinator.centerContent(in: scrollView)

        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.zoomScale = $zoomScale

        scrollView.minimumZoomScale = minimumZoomScale
        scrollView.maximumZoomScale = maximumZoomScale

        if !scrollView.isZooming && !scrollView.isDragging && !scrollView.isDecelerating {
            context.coordinator.hostingController?.rootView = content

            if context.coordinator.contentSize != contentSize {
                context.coordinator.hostingController?.view.frame = CGRect(origin: .zero, size: contentSize)
                scrollView.contentSize = contentSize
                context.coordinator.contentSize = contentSize
            }
        }

        let targetZoomScale = clampedZoomScale
        if abs(scrollView.zoomScale - targetZoomScale) > 0.001, !scrollView.isZooming {
            scrollView.setZoomScale(targetZoomScale, animated: false)
        }

        let obstructionChanged = context.coordinator.obstruction != obstruction
        context.coordinator.obstruction = obstruction
        context.coordinator.centerContent(in: scrollView)
        if obstructionChanged, !scrollView.isDragging, !scrollView.isDecelerating, !scrollView.isZooming,
           context.coordinator.contentFitsFreeArea(of: scrollView) {
            // A panel opened or closed: keep the whole floor in the middle of the free area.
            // A zoomed-in floor keeps the user's pan position.
            context.coordinator.resetOffset(in: scrollView)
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

        init(zoomScale: Binding<Double>) {
            self.zoomScale = zoomScale
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hostingController?.view
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            centerContent(in: scrollView)
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            zoomScale.wrappedValue = Double(scale)
            centerContent(in: scrollView)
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

        func contentFitsFreeArea(of scrollView: UIScrollView) -> Bool {
            guard let hostedView = hostingController?.view else { return false }
            return hostedView.frame.width <= scrollView.bounds.width - obstruction.left - obstruction.right + 0.5
                && hostedView.frame.height <= scrollView.bounds.height - obstruction.top - obstruction.bottom + 0.5
        }

        /// Puts content that fits the free area in its middle; larger content starts at its top-left edge.
        func resetOffset(in scrollView: UIScrollView) {
            let offset = CGPoint(x: -scrollView.contentInset.left, y: -scrollView.contentInset.top)
            if scrollView.contentOffset != offset {
                scrollView.setContentOffset(offset, animated: false)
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
