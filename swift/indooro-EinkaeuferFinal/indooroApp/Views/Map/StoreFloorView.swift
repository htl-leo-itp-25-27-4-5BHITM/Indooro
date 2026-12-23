import IndooroModels
import SwiftUI

/// Everything the floor drawing shows, as values in metres. No managers.
struct StoreFloorScene {
    var floor: StoreFloor
    var position: ShopperPosition?
    /// Only set when the heading is reliable.
    var headingRadians: Float?
    var stops: [ShoppingStop] = []
    var firstStopNumber = 1
    var activeStopID: String?
    /// Remaining route to the target or the active stop.
    var route: [CGPoint] = []
    var laterLegs: [[CGPoint]] = []
    /// Target of a searched product; not drawn during a tour.
    var target: CGPoint?
    var targetShelfID: Int64?
    /// False once the route starts at a finished stop.
    var startsAtEntrance = true
    var showsDiagnostics = false
    var beacons: [IndooroBeacon] = []

    /// Centre of the entrance, where a route starts while the position is unknown.
    var startFlagPoint: CGPoint? {
        guard position == nil, startsAtEntrance, let entrance = floor.elements.first(where: { $0.type == "entrance" }) else { return nil }
        let rect = MapZoneLabelLayout.rect(of: entrance)
        return CGPoint(x: rect.midX, y: rect.midY)
    }

    var highlightedShelfID: Int64? {
        stops.first { $0.id == activeStopID }?.shelfID ?? targetShelfID
    }
}

/// The store floor with shelves, labels, route and markers. Markers, labels and line widths keep their
/// on-screen size; `zoomScale` is the zoom the surrounding scroll view applies.
struct StoreFloorView: View {
    let scene: StoreFloorScene
    let pixelsPerMeter: Double
    var zoomScale: Double = 1

    private static let flagText = "Start: Eingang"

    @ScaledMetric(relativeTo: .caption) private var flagFontSize = MapZoneLabelLayout.minimumFontSize
    /// Same scale as the circle of `MapStopMarker`.
    @ScaledMetric(relativeTo: .footnote) private var markerUnit: CGFloat = 1

    var body: some View {
        let floor = scene.floor
        let width = CGFloat(floor.width * pixelsPerMeter)
        let height = CGFloat(floor.height * pixelsPerMeter)
        let zoom = CGFloat(max(zoomScale, 0.01))
        let card = RoundedRectangle(cornerRadius: Theme.Radius.floor / zoom, style: .continuous)
        // QR anchors and beacons are not fixtures.
        let fixtures = floor.elements.filter { !$0.isAnchor && $0.type != "beacon" }
        let flag = scene.startFlagPoint
        // No free place (very large text): the entrance gets its ordinary map label instead of the flag.
        let flagFrame = flag.flatMap(flagRect)

        ZStack(alignment: .topLeading) {
            card
                .fill(Theme.Colors.mapFloor)
                .overlay(card.stroke(Theme.Colors.controlOutline.opacity(0.4), lineWidth: 1 / zoom))

            if scene.showsDiagnostics {
                GridLines(step: pixelsPerMeter, columns: Int(floor.width), rows: Int(floor.height))
            }

            ForEach(fixtures) { element in
                ShelfView(
                    element: element, pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale,
                    isHighlighted: element.id == scene.highlightedShelfID
                )
            }

            ForEach(Array(scene.laterLegs.enumerated()), id: \.offset) { _, leg in
                line(leg).stroke(
                    Theme.Colors.route.opacity(0.5),
                    style: StrokeStyle(lineWidth: 4 / zoom, lineCap: .round, lineJoin: .round, dash: [0.1 / zoom, 9 / zoom])
                )
            }

            if scene.route.count > 1 {
                line(scene.route).stroke(
                    Theme.Colors.markerRing,
                    style: StrokeStyle(lineWidth: 10 / zoom, lineCap: .round, lineJoin: .round)
                )
                line(scene.route).stroke(
                    Theme.Colors.route,
                    style: StrokeStyle(lineWidth: 5 / zoom, lineCap: .round, lineJoin: .round)
                )
            }

            MapZoneLabelLayer(
                // With the start flag the entrance is already named.
                elements: flagFrame == nil ? floor.elements : floor.elements.filter { $0.type != "entrance" },
                pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale,
                floorSize: CGSize(width: floor.width, height: floor.height),
                obstacles: markerRects, avoid: routeRects, priorityID: scene.highlightedShelfID
            )
            .frame(width: width, height: height, alignment: .topLeading)

            if scene.showsDiagnostics {
                diagnostics
            }

            // Only with its flag: alone the ring reads as a position.
            if let flag, flagFrame != nil {
                Circle()
                    .fill(Theme.Colors.markerRing)
                    .overlay(Circle().strokeBorder(Theme.Colors.brand, lineWidth: 3))
                    .frame(width: 16, height: 16)
                    .scaleEffect(1 / zoom)
                    .position(floorPoint(flag))
            }

            if let rect = flagFrame {
                Label(LocalizedStringKey(Self.flagText), systemImage: "flag.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: min(flagFontSize, 17), weight: .semibold))
                    .foregroundStyle(Theme.Colors.brandText)
                    .fixedSize()
                    .frame(width: rect.width, height: rect.height)
                    .floatingControlSurface(cornerRadius: rect.height / 2)
                    .scaleEffect(1 / zoom)
                    .position(x: rect.midX / zoom, y: rect.midY / zoom)
            }

            ForEach(Array(scene.stops.enumerated()), id: \.element.id) { index, stop in
                let isActive = stop.id == scene.activeStopID
                MapStopMarker(number: scene.firstStopNumber + index, isActive: isActive)
                    .scaleEffect(1 / zoom)
                    .position(floorPoint(stop.mapPoint))
                    .zIndex(isActive ? 2 : 1)
            }

            if let target = scene.target {
                TargetMapMarker()
                    .scaleEffect(1 / zoom, anchor: .bottom)
                    .position(x: floorPoint(target).x, y: floorPoint(target).y - TargetMapMarker.size.height / 2)
                    .zIndex(3)
            }

            if let position = scene.position {
                UserLocationMarker(style: ShopperMarkerStyle(position), headingRadians: scene.headingRadians)
                    .scaleEffect(1 / zoom)
                    .position(floorPoint(position.point))
                    .animation(.linear(duration: 0.25), value: position.point)
                    .zIndex(4)
            }
        }
        .frame(width: width, height: height)
    }

    /// Metres to floor coordinates at zoom 1.
    private func floorPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * pixelsPerMeter, y: point.y * pixelsPerMeter)
    }

    /// Metres to on-screen points (label layout space).
    private func screen(_ point: CGPoint) -> CGPoint {
        let scale = pixelsPerMeter * max(zoomScale, 0.01)
        return CGPoint(x: point.x * scale, y: point.y * scale)
    }

    private func line(_ points: [CGPoint]) -> Path {
        Path { path in path.addLines(points.map(floorPoint)) }
    }

    /// The flag sits below, above or beside the entrance: the first place that stays clear of every block and its
    /// label and, if possible, of the route. `nil`: there is no such place.
    private func flagRect(at point: CGPoint) -> CGRect? {
        let flagFontSize = min(flagFontSize, 17)
        let text = MapZoneLabelLayout.textSize(Self.flagText, fontSize: flagFontSize)
        let size = CGSize(width: text.width + flagFontSize + 23, height: text.height + 12)
        let anchor = screen(point)
        let floorSize = screen(CGPoint(x: scene.floor.width, y: scene.floor.height))
        let blocks = scene.floor.elements
            .filter { $0.type != "entrance" && $0.type != "beacon" && !$0.isAnchor }
            .map { element -> CGRect in
                let rect = MapZoneLabelLayout.rect(of: element)
                let origin = screen(rect.origin), end = screen(CGPoint(x: rect.maxX, y: rect.maxY))
                return CGRect(x: origin.x, y: origin.y, width: end.x - origin.x, height: end.y - origin.y)
            }
        let x = min(max(anchor.x - size.width / 2, 4), max(4, floorSize.x - size.width - 4))
        let candidates = [14.0, 40].flatMap { gap in
            [
                // Beside the entrance first: shelf labels sit above and below their shelves.
                CGPoint(x: anchor.x + gap, y: anchor.y - size.height / 2),
                CGPoint(x: x, y: anchor.y + gap),
                CGPoint(x: x, y: anchor.y - gap - size.height),
            ]
        }.map { CGRect(origin: $0, size: size) }
        // Room for the label that sits beside a shelf.
        let labelBand = flagFontSize + 5
        let floor = CGRect(x: 0, y: 0, width: floorSize.x, height: floorSize.y)
        let route = routeRects
        let markers = stopAndPinRects
        let free = candidates.filter { rect in
            floor.contains(rect) && !markers.contains { rect.intersects($0) } && !blocks.contains { rect.intersects($0.insetBy(dx: -8, dy: -labelBand)) }
        }
        return free.first { rect in !route.contains { rect.intersects($0) } } ?? free.first
    }

    private func square(_ center: CGPoint, _ side: CGFloat) -> CGRect {
        CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }

    /// Screen areas of stop markers and pin.
    private var stopAndPinRects: [CGRect] {
        // The markers are round, so their box is taken a little smaller.
        var rects = scene.stops.map {
            square(screen($0.mapPoint), MapStopMarker.diameter(isActive: $0.id == scene.activeStopID)
                * min(markerUnit, MapStopMarker.maximumUnit) - 4)
        }
        if let target = scene.target {
            let tip = screen(target), size = TargetMapMarker.size
            rects.append(CGRect(x: tip.x - size.width / 2, y: tip.y - size.height, width: size.width, height: size.height))
        }
        return rects
    }

    /// Screen areas of the markers and the flag; labels never cover them.
    private var markerRects: [CGRect] {
        var rects = stopAndPinRects
        if let position = scene.position { rects.append(square(screen(position.point), 32)) }
        if let flag = scene.startFlagPoint { rects += [square(screen(flag), 16)] + [flagRect(at: flag)].compactMap(\.self) }
        return rects
    }

    /// Screen areas along the route segments, sampled; labels stay clear of them when there is room.
    private var routeRects: [CGRect] {
        ([scene.route] + scene.laterLegs).flatMap { points in
            zip(points, points.dropFirst()).flatMap { start, end -> [CGRect] in
                let a = screen(start), b = screen(end)
                let steps = max(1, Int(hypot(b.x - a.x, b.y - a.y) / 8))
                return (0...steps).map { step in
                    let t = CGFloat(step) / CGFloat(steps)
                    return square(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), 10)
                }
            }
        }
    }

    @ViewBuilder private var diagnostics: some View {
        ForEach(scene.beacons) { beacon in
            BeaconMapItem(beacon: beacon, pixelsPerMeter: pixelsPerMeter)
                .position(floorPoint(CGPoint(x: beacon.positionX, y: beacon.positionY)))
        }
        ForEach(scene.floor.elements.filter(\.isAnchor)) { anchor in
            Label(anchor.anchorId ?? "?", systemImage: "qrcode")
                .font(.caption2.weight(.bold))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, IndooroTokens.Spacing.value6px)
                .padding(.vertical, IndooroTokens.Spacing.value3px)
                .background(.thinMaterial, in: Capsule())
                .position(floorPoint(CGPoint(
                    x: anchor.x + (anchor.width ?? 1) / 2, y: anchor.y + (anchor.height ?? 1) / 2
                )))
        }
    }
}

#if DEBUG
/// Demo floor for the previews: the DEMO-MITTE proportions (thin 6 m × 1 m shelves).
enum StoreFloorPreview {
    static let floor: StoreFloor = {
        let shelves: [(String, String, Double, Double)] = [
            ("Milchprodukte", "520/1", 4, 3), ("Joghurt und Desserts", "520/2", 4, 6), ("Obst", "310/1", 14, 3),
            ("Gemüse", "310/2", 14, 6), ("Tiefkühl", "530/1", 4, 13), ("Tiefkühl Snacks", "530/2", 14, 13),
        ]
        var elements: [[String: Any]] = shelves.enumerated().map { index, shelf in
            ["id": index + 1, "type": "shelf", "label": shelf.0, "category": shelf.1,
             "x": shelf.2, "y": shelf.3, "width": 6, "height": 1]
        }
        elements.append(["id": 99, "type": "entrance", "label": "Eingang", "x": 0, "y": 9, "width": 1, "height": 3])
        let data = try! JSONSerialization.data(withJSONObject: elements)
        return StoreFloor(elements: try! JSONDecoder().decode([LayoutElement].self, from: data), width: 30, height: 20)
    }()

    static func stop(_ number: Int, shelfID: Int64, _ point: CGPoint) -> ShoppingStop {
        ShoppingStop(id: "\(number)", shelfID: shelfID, title: "Stopp \(number)", mapPoint: point,
                     items: [], orderSeed: number, routeTarget: nil)
    }

    static func tour(position: ShopperPosition?) -> StoreFloorScene {
        let start = position?.point ?? CGPoint(x: 0.5, y: 10.5)
        return StoreFloorScene(
            floor: floor, position: position,
            stops: [stop(1, shelfID: 1, CGPoint(x: 7, y: 4.5)), stop(2, shelfID: 3, CGPoint(x: 17, y: 4.5)),
                    stop(3, shelfID: 6, CGPoint(x: 17, y: 12.5))],
            activeStopID: "1",
            route: [start, CGPoint(x: 7, y: start.y), CGPoint(x: 7, y: 4.5)],
            laterLegs: [[CGPoint(x: 7, y: 4.5), CGPoint(x: 17, y: 4.5), CGPoint(x: 17, y: 12.5)]]
        )
    }

    static func view(_ scene: StoreFloorScene) -> some View {
        StoreFloorView(scene: scene, pixelsPerMeter: 12)
            .padding()
            .background(Theme.Colors.mapSurround)
    }

    static func position(_ source: PositionSource, trusted: Bool = true) -> ShopperPosition {
        ShopperPosition(point: CGPoint(x: 3, y: 10.5), source: source, isTrusted: trusted)
    }
}

#Preview("Ruhezustand") { StoreFloorPreview.view(StoreFloorScene(floor: StoreFloorPreview.floor)) }
#Preview("Ziel") {
    StoreFloorPreview.view(StoreFloorScene(
        floor: StoreFloorPreview.floor, target: CGPoint(x: 7, y: 4.5), targetShelfID: 1
    ))
}
#Preview("Tour") { StoreFloorPreview.view(StoreFloorPreview.tour(position: nil)) }
#Preview("Beacon") { StoreFloorPreview.view(StoreFloorPreview.tour(position: StoreFloorPreview.position(.beacon))) }
#Preview("Beacon unsicher") {
    StoreFloorPreview.view(StoreFloorPreview.tour(position: StoreFloorPreview.position(.beacon, trusted: false)))
}
#Preview("Selbst gesetzt") { StoreFloorPreview.view(StoreFloorPreview.tour(position: StoreFloorPreview.position(.manual))) }
#Preview("QR-Anker") { StoreFloorPreview.view(StoreFloorPreview.tour(position: StoreFloorPreview.position(.anchor))) }
#Preview("Simuliert") { StoreFloorPreview.view(StoreFloorPreview.tour(position: StoreFloorPreview.position(.simulated))) }
#endif
