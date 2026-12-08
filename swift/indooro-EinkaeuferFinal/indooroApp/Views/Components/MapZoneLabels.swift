import CoreGraphics
import IndooroModels
import SwiftUI

/// Pure label layout for the store map: one label per zone, collision-free for a given zoom.
/// No SwiftUI, so it is unit-testable. All zone geometry is in metres, label geometry in screen points.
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
    }

    /// Maximum distance in metres between two rectangles that still count as one zone.
    static let joinDistance: Double = 0.6
    static let labelGap: CGFloat = 4
    static let maxLabelWidth: CGFloat = 110
    static let labelPaddingX: CGFloat = 6
    static let labelPaddingY: CGFloat = 3

    /// Titles that are too generic once the number is dropped ("Gang 1" -> "Gang").
    private static let genericWords: Set<String> = ["gang", "regal", "reihe", "zone", "bereich"]

    // MARK: Titles

    static func zoneTitle(for element: LayoutElement) -> String? {
        guard !element.isEmptyMapZone, !element.isAnchor, element.type != "beacon",
              let full = element.displayMapTitle else { return nil }
        let head = (full.components(separatedBy: " – ").first ?? full)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !head.isEmpty else { return nil }
        return normalizedTitle(head)
    }

    static func normalizedTitle(_ title: String) -> String {
        guard let range = title.range(of: #"\s+\d+$"#, options: .regularExpression) else { return title }
        let stripped = String(title[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        if stripped.isEmpty { return title }
        let isSingleGeneric = !stripped.contains(" ") && genericWords.contains(stripped.lowercased())
        return isSingleGeneric ? title : stripped
    }

    // MARK: Zones

    static func rect(of element: LayoutElement) -> CGRect {
        CGRect(x: element.x, y: element.y, width: element.width ?? 1, height: element.height ?? 1)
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
        if !rects.contains(where: { $0.contains(center) }) {
            let nearest = rects.min { distanceSquared(center, to: $0) < distanceSquared(center, to: $1) } ?? rects[0]
            anchor = CGPoint(x: nearest.midX, y: nearest.midY)
        }
        return Zone(
            title: title,
            memberIDs: members.map(\.id),
            bounds: bounds,
            anchor: anchor,
            area: rects.reduce(0) { $0 + Double($1.width * $1.height) },
            isLandmark: members.contains { $0.type != "shelf" }
        )
    }

    private static func distanceSquared(_ p: CGPoint, to r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }

    // MARK: Visibility

    /// Deterministic size estimate: chars * 0.58 * font, wrapped to at most two lines.
    static func labelSize(for title: String, fontSize: CGFloat) -> CGSize {
        let textWidth = CGFloat(title.count) * 0.58 * fontSize
        let textMax = maxLabelWidth - 2 * labelPaddingX
        let lines: CGFloat = textWidth <= textMax ? 1 : 2
        let width = lines == 1 ? textWidth : textMax
        return CGSize(
            width: width + 2 * labelPaddingX,
            height: lines * fontSize * 1.25 + 2 * labelPaddingY
        )
    }

    /// Screen rectangle of a zone label (on-screen points, origin = floor origin * zoom).
    /// With `floorSize` (metres) the label is moved inward so it never hangs over the floor edge.
    static func screenRect(
        for zone: Zone, pixelsPerMeter: Double, zoomScale: Double, fontSize: CGFloat, floorSize: CGSize? = nil
    ) -> CGRect {
        let size = labelSize(for: zone.title, fontSize: fontSize)
        var cx = CGFloat(Double(zone.anchor.x) * pixelsPerMeter * zoomScale)
        var cy = CGFloat(Double(zone.anchor.y) * pixelsPerMeter * zoomScale)
        if let floorSize {
            let floorWidth = floorSize.width * CGFloat(pixelsPerMeter * zoomScale)
            let floorHeight = floorSize.height * CGFloat(pixelsPerMeter * zoomScale)
            if floorWidth > size.width { cx = min(max(cx, size.width / 2 + 2), floorWidth - size.width / 2 - 2) }
            if floorHeight > size.height { cy = min(max(cy, size.height / 2 + 2), floorHeight - size.height / 2 - 2) }
        }
        return CGRect(x: cx - size.width / 2, y: cy - size.height / 2, width: size.width, height: size.height)
    }

    /// Greedy pick by priority (landmarks, then larger area); drops labels that would touch a chosen one.
    static func visibleZones(
        _ zones: [Zone],
        pixelsPerMeter: Double,
        zoomScale: Double,
        fontSize: CGFloat = 11,
        floorSize: CGSize? = nil
    ) -> [Zone] {
        let ranked = zones.enumerated().sorted { lhs, rhs in
            let a = lhs.element, b = rhs.element
            if a.isLandmark != b.isLandmark { return a.isLandmark }
            if a.area != b.area { return a.area > b.area }
            if a.title != b.title { return a.title < b.title }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var chosen: [Zone] = []
        var chosenRects: [CGRect] = []
        for zone in ranked {
            let rect = screenRect(for: zone, pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale, fontSize: fontSize, floorSize: floorSize)
            // Inflating both rects by gap/2 keeps at least `labelGap` points between labels.
            let padded = rect.insetBy(dx: -labelGap / 2, dy: -labelGap / 2)
            if chosenRects.contains(where: { padded.intersects($0.insetBy(dx: -labelGap / 2, dy: -labelGap / 2)) }) {
                continue
            }
            chosen.append(zone)
            chosenRects.append(rect)
        }
        return chosen
    }
}

/// One readable label per map zone at constant on-screen size. Place it in the floor ZStack (topLeading,
/// floor coordinates) above the shelves; `zoomScale` is the scroll view zoom applied to the whole floor.
struct MapZoneLabelLayer: View {
    private let zones: [MapZoneLabelLayout.Zone]
    private let pixelsPerMeter: Double
    private let zoomScale: Double
    private let floorSize: CGSize?

    /// `floorSize` in metres keeps labels inside the floor.
    init(elements: [LayoutElement], pixelsPerMeter: Double, zoomScale: Double, floorSize: CGSize? = nil) {
        self.floorSize = floorSize
        self.zones = MapZoneLabelLayout.zones(from: elements)
        self.pixelsPerMeter = pixelsPerMeter
        self.zoomScale = max(zoomScale, 0.01)
    }

    var body: some View {
        MapZoneLabelContent(zones: zones, pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale, floorSize: floorSize)
            // Cap Dynamic Type so labels never outgrow the map.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct MapZoneLabelContent: View {
    let zones: [MapZoneLabelLayout.Zone]
    let pixelsPerMeter: Double
    let zoomScale: Double
    let floorSize: CGSize?

    @ScaledMetric(relativeTo: .caption) private var fontSize: CGFloat = 11

    var body: some View {
        let visible = MapZoneLabelLayout.visibleZones(
            zones, pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale, fontSize: fontSize, floorSize: floorSize
        )
        ZStack(alignment: .topLeading) {
            ForEach(visible, id: \.memberIDs) { zone in
                // Same rectangle as the overlap check, so what is drawn is what was tested.
                let rect = MapZoneLabelLayout.screenRect(
                    for: zone, pixelsPerMeter: pixelsPerMeter, zoomScale: zoomScale,
                    fontSize: fontSize, floorSize: floorSize
                )
                label(zone, width: rect.width, singleLine: rect.height < fontSize * 2.5)
                    // Counter-scale the floor zoom, then centre on the label position (floor coordinates).
                    .scaleEffect(1 / zoomScale)
                    .position(x: rect.midX / zoomScale, y: rect.midY / zoomScale)
            }
        }
    }

    private func label(_ zone: MapZoneLabelLayout.Zone, width: CGFloat, singleLine: Bool) -> some View {
        Text(zone.title)
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            // A label sized for one line shrinks a little instead of wrapping a short word.
            .lineLimit(singleLine ? 1 : 2)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, MapZoneLabelLayout.labelPaddingX)
            .padding(.vertical, MapZoneLabelLayout.labelPaddingY)
            .frame(width: width)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(.systemBackground).opacity(0.82))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
    }
}
