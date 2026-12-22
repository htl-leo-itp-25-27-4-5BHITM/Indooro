import IndooroModels
import SwiftUI
import UIKit

/// Pure label layout for the store map: one label per zone, collision-free for a given zoom.
/// No view code, so it is unit-testable. All zone geometry is in metres, label geometry in screen points.
enum MapZoneLabelLayout {
    struct Zone: Equatable {
        let title: String
        let memberIDs: [Int64]
        /// Bounding box of all members in metres.
        let bounds: CGRect
        /// Label anchor in metres, always inside one member rectangle.
        let anchor: CGPoint
        /// Summed member area in square metres.
        let area: Double
        /// Non-shelf elements (entrance, checkout) win collisions against shelf zones.
        let isLandmark: Bool
        /// Block the label belongs to, in metres: the whole zone, or the member at the anchor if the zone
        /// is not a filled rectangle.
        let host: CGRect
        let category: String?
    }

    /// Where a zone title is drawn (on-screen points, origin = floor origin * zoom).
    struct Placement: Equatable {
        let zone: Zone
        /// Title, possibly broken into two lines.
        let text: String
        let rect: CGRect
        let isInside: Bool
    }

    /// Maximum distance in metres between two rectangles that still count as one zone.
    static let joinDistance: Double = 0.6
    static let labelGap: CGFloat = 4
    static let labelPaddingX: CGFloat = 4
    static let labelPaddingY: CGFloat = 1
    /// Smallest on-screen size of a map label.
    static let minimumFontSize: CGFloat = 13
    /// Distance between a block and a label placed beside it.
    static let besideGap: CGFloat = 2

    /// Titles that are too generic once the number is dropped ("Gang 1" -> "Gang").
    private static let genericWords: Set<String> = ["gang", "regal", "reihe", "zone", "bereich"]

    // MARK: Titles

    static func zoneTitle(for element: LayoutElement) -> String? {
        guard !element.isEmptyMapZone, !element.isAnchor, element.type != "beacon",
              let area = element.productArea else { return nil }
        return normalizedTitle(area)
    }

    static func normalizedTitle(_ title: String) -> String {
        guard let range = title.range(of: #"\s+\d+$"#, options: .regularExpression) else { return title }
        let stripped = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        if stripped.isEmpty { return title }
        let isSingleGeneric = !stripped.contains(" ") && genericWords.contains(stripped.lowercased())
        return isSingleGeneric ? title : stripped
    }

    // MARK: Zones

    /// Axis-aligned bounds of an element as drawn (rotation around its centre), in metres.
    static func rect(of element: LayoutElement) -> CGRect {
        let rect = CGRect(x: element.x, y: element.y, width: element.width ?? 1, height: element.height ?? 1)
        guard let degrees = element.rotation, degrees != 0 else { return rect }
        let radians = degrees * .pi / 180
        let width = abs(rect.width * cos(radians)) + abs(rect.height * sin(radians))
        let height = abs(rect.width * sin(radians)) + abs(rect.height * cos(radians))
        return CGRect(x: rect.midX - width / 2, y: rect.midY - height / 2, width: width, height: height)
    }

    static func zones(from elements: [LayoutElement]) -> [Zone] {
        var byTitle: [String: [LayoutElement]] = [:]
        var order: [String] = []
        for element in elements {
            guard let title = zoneTitle(for: element) else { continue }
            if byTitle[title] == nil { order.append(title) }
            byTitle[title, default: []].append(element)
        }

        var result: [Zone] = []
        for title in order {
            let group = byTitle[title] ?? []
            for component in components(of: group) {
                result.append(makeZone(title: title, members: component))
            }
        }
        return result
    }

    private static func touches(_ a: CGRect, _ b: CGRect) -> Bool {
        let dx = max(0, max(a.minX, b.minX) - min(a.maxX, b.maxX))
        let dy = max(0, max(a.minY, b.minY) - min(a.maxY, b.maxY))
        return dx <= joinDistance && dy <= joinDistance
    }

    /// Connected components via union-find.
    private static func components(of group: [LayoutElement]) -> [[LayoutElement]] {
        var parent = Array(group.indices)
        func find(_ start: Int) -> Int {
            var i = start
            while parent[i] != i {
                parent[i] = parent[parent[i]]
                i = parent[i]
            }
            return i
        }
        let rects = group.map(rect(of:))
        for i in group.indices {
            for j in group.indices where j > i && touches(rects[i], rects[j]) {
                let a = find(i), b = find(j)
                if a != b { parent[max(a, b)] = min(a, b) }
            }
        }
        var buckets: [Int: [LayoutElement]] = [:]
        var roots: [Int] = []
        for i in group.indices {
            let root = find(i)
            if buckets[root] == nil { roots.append(root) }
            buckets[root, default: []].append(group[i])
        }
        return roots.map { buckets[$0] ?? [] }
    }

    private static func makeZone(title: String, members: [LayoutElement]) -> Zone {
        let rects = members.map(rect(of:))
        let bounds = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        var anchor = center
        let nearest = rects.min { distanceSquared(center, to: $0) < distanceSquared(center, to: $1) } ?? rects[0]
        if !rects.contains(where: { $0.contains(center) }) {
            anchor = CGPoint(x: nearest.midX, y: nearest.midY)
        }
        let area = rects.reduce(0) { $0 + Double($1.width * $1.height) }
        return Zone(
            title: title,
            memberIDs: members.map(\.id),
            bounds: bounds,
            anchor: anchor,
            area: area,
            isLandmark: members.contains { $0.type != "shelf" },
            host: area >= 0.6 * Double(bounds.width * bounds.height) ? bounds : nearest,
            category: members.first?.category
        )
    }

    private static func distanceSquared(_ p: CGPoint, to r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }

    // MARK: Placement

    /// Exact size of the drawn text, so the collision check matches the screen.
    static func textSize(_ text: String, fontSize: CGFloat) -> CGSize {
        let size = (text as NSString).size(
            withAttributes: [.font: UIFont.systemFont(ofSize: fontSize, weight: .semibold)]
        )
        return CGSize(width: ceil(size.width), height: ceil(size.height))
    }

    /// The title on one line and, if it has spaces, on the two most balanced lines.
    static func lineVariants(of title: String) -> [String] {
        let words = title.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [title] }
        let splits = (1..<words.count).map {
            [words[..<$0].joined(separator: " "), words[$0...].joined(separator: " ")]
        }
        let best = splits.min { max($0[0].count, $0[1].count) < max($1[0].count, $1[1].count) }!
        return [title, best.joined(separator: "\n")]
    }

    /// Greedy placement by priority (landmarks, then larger area). A title goes into its block if it fits,
    /// otherwise beside it (above, below, right, left). A title without free space is left out, so labels
    /// never overlap each other, a block, an obstacle or the route. Zooming in shows the rest.
    /// - Parameters:
    ///   - blocks: all drawn blocks in metres.
    ///   - obstacles: screen rects no label may touch (markers).
    ///   - avoid: screen rects no label outside its block may touch (route).
    ///   - priorityID: element whose zone is placed first (target or active stop).
    static func placements(
        _ zones: [Zone],
        blocks: [CGRect] = [],
        pixelsPerMeter: Double,
        zoomScale: Double,
        fontSize: CGFloat = minimumFontSize,
        floorSize: CGSize? = nil,
        obstacles: [CGRect] = [],
        avoid: [CGRect] = [],
        priorityID: Int64? = nil
    ) -> [Placement] {
        let scale = CGFloat(pixelsPerMeter * zoomScale)
        func screen(_ rect: CGRect) -> CGRect {
            rect.applying(CGAffineTransform(scaleX: scale, y: scale))
        }
        let floor = floorSize.map { screen(CGRect(origin: .zero, size: $0)) }
        let screenBlocks = blocks.map(screen)
        let ranked = zones.enumerated().sorted { lhs, rhs in
            let a = lhs.element, b = rhs.element
            let aFirst = priorityID.map(a.memberIDs.contains) ?? false
            if aFirst != (priorityID.map(b.memberIDs.contains) ?? false) { return aFirst }
            if a.isLandmark != b.isLandmark { return a.isLandmark }
            if a.area != b.area { return a.area > b.area }
            if a.title != b.title { return a.title < b.title }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var result: [Placement] = []
        for zone in ranked {
            let host = screen(zone.host)
            let variants = lineVariants(of: zone.title).map { text -> (String, CGSize) in
                let size = textSize(text, fontSize: fontSize)
                return (text, CGSize(width: size.width + 2 * labelPaddingX, height: size.height + 2 * labelPaddingY))
            }
            func isFree(_ rect: CGRect, isInside: Bool, avoiding: [CGRect]) -> Bool {
                if let floor, !floor.insetBy(dx: -0.5, dy: -0.5).contains(rect) { return false }
                let spaced = rect.insetBy(dx: -labelGap + 0.01, dy: -labelGap + 0.01)
                if result.contains(where: { spaced.intersects($0.rect) }) { return false }
                if (obstacles + avoiding).contains(where: { rect.intersects($0) }) { return false }
                return isInside || !screenBlocks.contains { rect.intersects($0.insetBy(dx: 0.5, dy: 0.5)) }
            }
            func candidates(_ size: CGSize) -> [CGRect] {
                var x = host.midX - size.width / 2, y = host.midY - size.height / 2
                if let floor {
                    x = min(max(x, floor.minX), max(floor.minX, floor.maxX - size.width))
                    y = min(max(y, floor.minY), max(floor.minY, floor.maxY - size.height))
                }
                // A marker on the block itself: also try just beyond it.
                let onHost = obstacles.filter { $0.intersects(host) }
                return [
                    CGPoint(x: x, y: host.minY - besideGap - size.height),
                    CGPoint(x: x, y: host.maxY + besideGap),
                    CGPoint(x: host.maxX + besideGap, y: y),
                    CGPoint(x: host.minX - besideGap - size.width, y: y),
                ].map { CGRect(origin: $0, size: size) }
                + onHost.flatMap { marker in
                    [marker.minY - size.height, marker.maxY].map { CGRect(origin: CGPoint(x: x, y: $0), size: size) }
                }
            }

            var placed: Placement?
            for (text, size) in variants where placed == nil {
                let rect = CGRect(
                    x: host.midX - size.width / 2, y: host.midY - size.height / 2,
                    width: size.width, height: size.height
                )
                // The padding may touch the block's edge; the glyphs may not.
                if host.insetBy(dx: -0.5, dy: -labelPaddingY - 0.5).contains(rect),
                   isFree(rect, isInside: true, avoiding: []) {
                    placed = Placement(zone: zone, text: text, rect: rect, isInside: true)
                }
            }
            for (text, size) in variants where placed == nil {
                if let rect = candidates(size).first(where: { isFree($0, isInside: false, avoiding: avoid) }) {
                    placed = Placement(zone: zone, text: text, rect: rect, isInside: false)
                }
            }
            // No room beside the route: a label over the route beats a missing one. The target or current stop is
            // always named, over another block if need be.
            let isPriority = priorityID.map(zone.memberIDs.contains) ?? false
            for relaxed in [false, true] where placed == nil && (!relaxed || isPriority) {
                for (text, size) in variants where placed == nil {
                    if let rect = candidates(size).first(where: { isFree($0, isInside: relaxed, avoiding: []) }) {
                        placed = Placement(zone: zone, text: text, rect: rect, isInside: false)
                    }
                }
            }
            if let placed { result.append(placed) }
        }
        return result
    }
}

/// One readable label per map zone at constant on-screen size. Place it in the floor ZStack (topLeading,
/// floor coordinates) above the shelves; `zoomScale` is the scroll view zoom applied to the whole floor.
struct MapZoneLabelLayer: View {
    let elements: [LayoutElement]
    let pixelsPerMeter: Double
    let zoomScale: Double
    /// In metres; keeps labels inside the floor.
    var floorSize: CGSize?
    var obstacles: [CGRect] = []
    var avoid: [CGRect] = []
    var priorityID: Int64?

    var body: some View {
        MapZoneLabelContent(layer: self)
            // Cap Dynamic Type so labels never outgrow the map.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MapZoneLabelContent: View {
    let layer: MapZoneLabelLayer

    @ScaledMetric(relativeTo: .caption) private var scaledSize = MapZoneLabelLayout.minimumFontSize

    var body: some View {
        let fontSize = max(MapZoneLabelLayout.minimumFontSize, scaledSize)
        let zoom = max(layer.zoomScale, 0.01)
        let placements = MapZoneLabelLayout.placements(
            MapZoneLabelLayout.zones(from: layer.elements),
            blocks: layer.elements.filter { !$0.isAnchor && $0.type != "beacon" }.map(MapZoneLabelLayout.rect(of:)),
            pixelsPerMeter: layer.pixelsPerMeter, zoomScale: zoom, fontSize: fontSize,
            floorSize: layer.floorSize, obstacles: layer.obstacles, avoid: layer.avoid, priorityID: layer.priorityID
        )
        ZStack(alignment: .topLeading) {
            ForEach(placements, id: \.zone.memberIDs) { placement in
                label(placement, fontSize: fontSize)
                    // Counter-scale the floor zoom, then centre on the label position (floor coordinates).
                    .scaleEffect(1 / zoom)
                    .position(x: placement.rect.midX / zoom, y: placement.rect.midY / zoom)
            }
        }
    }

    private func label(_ placement: MapZoneLabelLayout.Placement, fontSize: CGFloat) -> some View {
        let zone = placement.zone
        let color = zone.isLandmark && zone.category == nil
            ? Theme.Colors.brandText
            : Theme.ShelfHue(category: zone.category).style.text
        // In dark mode the beside label sits on the dark floor, where the hue text colour (a light tint) reads.
        return Text(placement.text)
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .fixedSize()
            .frame(width: placement.rect.width, height: placement.rect.height)
            .background(
                placement.isInside ? Color.clear : Theme.Colors.mapFloor.opacity(0.9),
                in: RoundedRectangle(cornerRadius: Theme.Radius.shelf, style: .continuous)
            )
    }
}
