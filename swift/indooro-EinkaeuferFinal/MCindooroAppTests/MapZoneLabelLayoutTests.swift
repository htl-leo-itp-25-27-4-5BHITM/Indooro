import IndooroModels
import XCTest
@testable import MCindooroApp

@MainActor
final class MapZoneLabelLayoutTests: XCTestCase {
    private func element(
        _ id: Int64, _ label: String?, _ x: Double, _ y: Double,
        w: Double = 2, h: Double = 1, type: String = "shelf"
    ) throws -> LayoutElement {
        var json: [String: Any] = ["id": id, "type": type, "x": x, "y": y, "width": w, "height": h]
        if let label { json["label"] = label }
        let data = try JSONSerialization.data(withJSONObject: json)
        return try JSONDecoder().decode(LayoutElement.self, from: data)
    }

    func testTitleNormalisation() throws {
        XCTAssertEqual(MapZoneLabelLayout.zoneTitle(for: try element(1, "Wurst SB 1", 0, 0)), "Wurst SB")
        XCTAssertEqual(MapZoneLabelLayout.zoneTitle(for: try element(2, "Kassa 2", 0, 0, type: "wall")), "Kassa")
        XCTAssertEqual(MapZoneLabelLayout.zoneTitle(for: try element(3, "Gang 1", 0, 0)), "Gang 1")
        XCTAssertEqual(MapZoneLabelLayout.zoneTitle(for: try element(4, "Gang 3 – Obst & Gemüse", 0, 0)), "Obst & Gemüse")
        XCTAssertEqual(MapZoneLabelLayout.zoneTitle(for: try element(5, "Drogerie & Körperpflege", 0, 0)), "Drogerie & Körperpflege")
        XCTAssertNil(MapZoneLabelLayout.zoneTitle(for: try element(6, "Leer", 0, 0)))
        XCTAssertNil(MapZoneLabelLayout.zoneTitle(for: try element(7, "Beacon 1", 0, 0, type: "beacon")))
        XCTAssertNil(MapZoneLabelLayout.zoneTitle(for: try element(8, nil, 0, 0)))
    }

    func testTouchingShelvesFormOneZoneAndFarOnesTwo() throws {
        let near = [
            try element(1, "Wurst SB 1", 0, 0),
            try element(2, "Wurst SB 2", 2, 0),
            try element(3, "Wurst SB 3", 4.5, 0)
        ]
        XCTAssertEqual(MapZoneLabelLayout.zones(from: near).count, 1)

        let far = near + [try element(4, "Wurst SB 4", 20, 15)]
        XCTAssertEqual(MapZoneLabelLayout.zones(from: far).count, 2)
    }

    func testFourDrogerieShelvesGiveOneLabel() throws {
        let shelves = [
            try element(1, "Drogerie & Körperpflege", 0, 0),
            try element(2, "Drogerie & Körperpflege", 2, 0),
            try element(3, "Drogerie & Körperpflege", 0, 1),
            try element(4, "Drogerie & Körperpflege", 2, 1)
        ]
        let zones = MapZoneLabelLayout.zones(from: shelves)
        XCTAssertEqual(zones.count, 1)
        XCTAssertEqual(MapZoneLabelLayout.placements(zones, pixelsPerMeter: 12, zoomScale: 1).count, 1)
    }

    func testAnchorLiesInsideMemberForLShapedZone() throws {
        let l = [
            try element(1, "Tiefkühl", 0, 0, w: 6, h: 1),
            try element(2, "Tiefkühl", 0, 1, w: 1, h: 6)
        ]
        let zone = try XCTUnwrap(MapZoneLabelLayout.zones(from: l).first)
        // Bounding box centre (3, 3.5) is outside both arms.
        let inside = l.contains { MapZoneLabelLayout.rect(of: $0).contains(zone.anchor) }
        XCTAssertTrue(inside)
    }

    func testCrowdedZonesNeverOverlapAndTheLargerOneStaysCloser() throws {
        let elements = [
            try element(1, "Molkerei", 0, 0, w: 4, h: 2),
            try element(2, "Backwaren", 5, 0, w: 2, h: 1)
        ]
        let zones = MapZoneLabelLayout.zones(from: elements)
        XCTAssertEqual(zones.count, 2)

        let overview = place(zones, elements, zoom: 1)
        XCTAssertEqual(overview.first?.zone.title, "Molkerei")
        assertNoOverlap(overview, elements, scale: 12)

        let zoomed = place(zones, elements, zoom: 6)
        XCTAssertEqual(Set(zoomed.map(\.zone.title)), ["Molkerei", "Backwaren"])
        XCTAssertTrue(zoomed.allSatisfy(\.isInside))
    }

    func testLandmarkBeatsLargerShelfZone() throws {
        let elements = [
            try element(1, "Eingang / Ausgang", 2, 24, w: 3, h: 1, type: "entrance"),
            try element(2, "Aktionen", 2, 23, w: 8, h: 4)
        ]
        let zones = MapZoneLabelLayout.zones(from: elements)
        let visible = MapZoneLabelLayout.placements(zones, pixelsPerMeter: 12, zoomScale: 1)
        XCTAssertEqual(visible.first?.zone.title, "Eingang / Ausgang")
    }

    func testSparMarktSampleHasNoOverlappingLabels() throws {
        var elements: [LayoutElement] = [
            try element(1, "Eingang / Ausgang", 2, 24, w: 3, h: 1, type: "entrance"),
            try element(2, "Kassa 1", 19, 21, w: 1, h: 2, type: "wall"),
            try element(3, "Kassa 2", 22, 21, w: 1, h: 2, type: "wall")
        ]
        var nextID: Int64 = 10
        for row in 0..<4 {
            for col in 0..<6 {
                let name = row < 2 ? "Wurst SB \(col + 1)" : "Drogerie & Körperpflege"
                elements.append(try element(nextID, name, Double(2 + col * 2), Double(3 + row * 2)))
                nextID += 1
            }
        }
        let zones = MapZoneLabelLayout.zones(from: elements)
        for zoom in [1.0, 2.0, 4.0, 8.0] {
            assertNoOverlap(place(zones, elements, zoom: zoom), elements, scale: 12 * zoom)
        }
    }

    /// DEMO-MITTE: 6 m × 1 m shelves are too thin for a label at overview zoom (14 pt/m on a large iPhone).
    func testThinShelvesAreLabelledBesideWithoutOverlap() throws {
        let elements = [
            try element(1, "Milchprodukte", 4, 3, w: 6), try element(2, "Joghurt und Desserts", 4, 6, w: 6),
            try element(3, "Obst", 14, 3, w: 6), try element(4, "Gemüse", 14, 6, w: 6),
            try element(5, "Tiefkühl", 4, 13, w: 6), try element(6, "Tiefkühl Snacks", 14, 13, w: 6)
        ]
        let zones = MapZoneLabelLayout.zones(from: elements)
        for scale in [12.0, 14.0] {
            let placed = MapZoneLabelLayout.placements(
                zones, blocks: elements.map(MapZoneLabelLayout.rect(of:)), pixelsPerMeter: scale, zoomScale: 1,
                floorSize: CGSize(width: 30, height: 20)
            )
            XCTAssertEqual(placed.count, 6, "every shelf keeps its name at \(scale) pt/m")
            XCTAssertFalse(placed.contains(where: \.isInside))
            assertNoOverlap(placed, elements, scale: scale)
        }
    }

    func testLabelsStayClearOfMarkers() throws {
        let elements = [try element(1, "Molkerei", 4, 4, w: 6, h: 1)]
        let marker = CGRect(x: 60, y: 20, width: 32, height: 28)
        let placed = MapZoneLabelLayout.placements(
            MapZoneLabelLayout.zones(from: elements), blocks: elements.map(MapZoneLabelLayout.rect(of:)),
            pixelsPerMeter: 12, zoomScale: 1, obstacles: [marker]
        )
        XCTAssertEqual(placed.count, 1)
        XCTAssertFalse(placed[0].rect.intersects(marker))
    }

    /// A tour stop sits in the middle of its thin shelf; the shelf must not lose its name.
    func testShelfWithMarkerOnItKeepsItsLabel() throws {
        let elements = [try element(1, "Milchprodukte", 4, 3, w: 6), try element(2, "Obst", 14, 3, w: 6)]
        let marker = CGRect(x: 84, y: 35, width: 28, height: 28)
        let placed = MapZoneLabelLayout.placements(
            MapZoneLabelLayout.zones(from: elements), blocks: elements.map(MapZoneLabelLayout.rect(of:)),
            pixelsPerMeter: 14, zoomScale: 1, floorSize: CGSize(width: 30, height: 20),
            obstacles: [marker], priorityID: 1
        )
        XCTAssertEqual(placed.map(\.zone.title), ["Milchprodukte", "Obst"])
        XCTAssertFalse(placed[0].rect.intersects(marker))
    }

    private func place(
        _ zones: [MapZoneLabelLayout.Zone], _ elements: [LayoutElement], zoom: Double
    ) -> [MapZoneLabelLayout.Placement] {
        MapZoneLabelLayout.placements(
            zones, blocks: elements.map(MapZoneLabelLayout.rect(of:)), pixelsPerMeter: 12, zoomScale: zoom
        )
    }

    private func assertNoOverlap(
        _ placed: [MapZoneLabelLayout.Placement], _ elements: [LayoutElement], scale: Double
    ) {
        for (i, label) in placed.enumerated() {
            for other in placed.dropFirst(i + 1) {
                XCTAssertFalse(label.rect.intersects(other.rect), "\(label.text) vs \(other.text)")
            }
            for element in elements where !label.isInside {
                let block = MapZoneLabelLayout.rect(of: element)
                    .applying(CGAffineTransform(scaleX: scale, y: scale)).insetBy(dx: 0.5, dy: 0.5)
                XCTAssertFalse(label.rect.intersects(block), "\(label.text) covers a shelf")
            }
        }
    }
}
