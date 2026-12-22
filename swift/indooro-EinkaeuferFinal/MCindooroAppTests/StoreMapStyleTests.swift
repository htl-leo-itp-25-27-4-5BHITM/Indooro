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

    func testAdapterDerivesSource() {
        let point = CGPoint(x: 2, y: 3)
        func source(_ usesBeacons: Bool, _ ownInput: CGPoint?) -> PositionSource? {
            MapView.shopperPosition(
                point: point, isTrusted: true, usesBeacons: usesBeacons, ownInputPoint: ownInput
            )?.source
        }
        XCTAssertEqual(source(false, nil), .manual)
        XCTAssertEqual(source(true, point), .manual)
        XCTAssertEqual(source(true, CGPoint(x: 9, y: 9)), .beacon)
        XCTAssertNil(MapView.shopperPosition(point: nil, isTrusted: false, usesBeacons: true, ownInputPoint: nil))
    }

    private func rgb(_ color: Color, _ appearance: UIUserInterfaceStyle) -> RGB {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: appearance))
            .getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGB(r, g, b)
    }
}
