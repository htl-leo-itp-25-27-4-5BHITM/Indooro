import SwiftUI
import XCTest
@testable import MCindooroApp

@MainActor
final class StoreMapStyleTests: XCTestCase {
    func testHueComesFromCategoryPrefix() {
        let expected: [String: Theme.ShelfHue] = [
            "310/1": .green, "520/2": .blue, "130/3": .amber, "540": .amber,
            "530/4": .cyan, "420/5": .terracotta, "510/6": .violet, "999/1": .neutral
        ]
        for (category, hue) in expected {
            XCTAssertEqual(Theme.ShelfHue(category: category), hue, category)
        }
        XCTAssertEqual(Theme.ShelfHue(category: nil), .neutral)
    }

    func testShelfStrokeAndTextContrast() {
        for appearance in [UIUserInterfaceStyle.light, .dark] {
            let floor = rgb(Theme.Colors.mapFloor, appearance)
            for hue in Theme.ShelfHue.allCases {
                let style = hue.style
                XCTAssertGreaterThanOrEqual(
                    AccessibilityPalette.contrastRatio(rgb(style.stroke, appearance), floor), 3, "\(hue) stroke"
                )
                XCTAssertGreaterThanOrEqual(
                    AccessibilityPalette.contrastRatio(rgb(style.text, appearance), rgb(style.fill, appearance)),
                    4.5, "\(hue) text"
                )
            }
        }
    }

    func testMarkerPerSourceAndTrust() {
        func style(_ source: PositionSource, _ trusted: Bool) -> ShopperMarkerStyle {
            ShopperMarkerStyle(ShopperPosition(point: .zero, source: source, isTrusted: trusted))
        }
        XCTAssertEqual(style(.beacon, true), .beacon)
        XCTAssertEqual(style(.beacon, false), .beaconUntrusted)
        XCTAssertEqual(style(.manual, true), .ownInput)
        XCTAssertEqual(style(.anchor, true), .ownInput)
        XCTAssertEqual(style(.simulated, true), .simulated)
        XCTAssertEqual(style(.simulated, false), .simulated)
    }

    private func rgb(_ color: Color, _ appearance: UIUserInterfaceStyle) -> RGB {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: appearance))
            .getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGB(r, g, b)
    }
}

final class MapCameraTests: XCTestCase {
    private let floor = CGSize(width: 30, height: 20)
    private let leg = [CGRect(x: 1, y: 10, width: 0, height: 0), CGRect(x: 4, y: 3, width: 6, height: 1)]

    func testATourShowsTheWholeFloorWhileItIsLegible() {
        let rect = MapCamera.tourRect(floor: floor, free: CGSize(width: 360, height: 300), leg: leg)
        XCTAssertEqual(rect, CGRect(origin: .zero, size: floor))
    }

    func testATooSmallFreeAreaShowsTheCurrentLeg() {
        let rect = MapCamera.tourRect(floor: floor, free: CGSize(width: 360, height: 100), leg: leg)
        XCTAssertEqual(rect, CGRect(x: 1, y: 3, width: 9, height: 7))
    }

    func testTheOverviewContainsTheWholeFloorAndCentresIt() {
        let content = CGRect(x: 400, y: 900, width: 720, height: 480)
        let free = CGSize(width: 360, height: 500)
        let pose = MapCamera.pose(rect: content, floor: content, free: free, margin: .zero, zoom: 0.5...0.5)
        XCTAssertEqual(pose.zoom, 0.5)
        XCTAssertEqual(pose.center, CGPoint(x: content.midX, y: content.midY))
    }

    func testALegKeepsItsMarginAndStaysOnTheFloor() {
        let content = CGRect(x: 0, y: 0, width: 720, height: 480)
        let free = CGSize(width: 360, height: 200)
        let pose = MapCamera.pose(
            rect: CGRect(x: 0, y: 0, width: 200, height: 100), floor: content, free: free,
            margin: CGSize(width: 48, height: 48), zoom: 0.4...1
        )
        XCTAssertEqual(pose.zoom, 1, accuracy: 0.001)
        // The view does not leave the floor by more than the slack for markers.
        XCTAssertEqual(pose.center.x - free.width / 2 / pose.zoom, -12 / pose.zoom, accuracy: 0.001)
        XCTAssertEqual(pose.center.y - free.height / 2 / pose.zoom, -12 / pose.zoom, accuracy: 0.001)
    }
}
