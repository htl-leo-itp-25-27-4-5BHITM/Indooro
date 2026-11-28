import SwiftUI
import UIKit
import XCTest
@testable import MCindooroApp

@MainActor
final class IndooroTokensTests: XCTestCase {
    private func token(_ path: String) throws -> [String: Any] {
        // Read the shared source from the checkout, including on CI simulators.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("design-tokens/tokens.json"))
        let source = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        func resolve(_ path: String) throws -> [String: Any] {
            var node = source
            for part in path.split(separator: ".") {
                node = try XCTUnwrap(node[String(part)] as? [String: Any])
            }
            if let alias = node["$value"] as? String, alias.hasPrefix("{"), alias.hasSuffix("}") {
                return try resolve(String(alias.dropFirst().dropLast()))
            }
            return try XCTUnwrap(node["$value"] as? [String: Any])
        }
        return try resolve(path)
    }

    func testGeneratedColorsMatchSourceIncludingAliasAndAlpha() throws {
        for (path, color) in [
            ("color.brand.primary", IndooroTokens.Color.brandPrimary),
            ("color.brand.accent", IndooroTokens.Color.brandAccent),
            ("color.palette.hex-102a3b33", IndooroTokens.Color.paletteHex102a3b33),
            ("color.palette.hex-ffffff", IndooroTokens.Color.paletteHexFfffff),
        ] {
            let value = try token(path)
            let components = try XCTUnwrap(value["components"] as? [Double])
            let alpha = try XCTUnwrap(value["alpha"] as? Double)
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            XCTAssertTrue(UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a), path)
            for (actual, expected) in zip([r, g, b, a], components + [alpha]) {
                XCTAssertEqual(Double(actual), expected, accuracy: 0.000001, path)
            }
        }
    }

    func testGeneratedDimensionsMatchSourceInPoints() throws {
        for (path, actual) in [
            ("space.8px", IndooroTokens.Spacing.value8px),
            ("space.16px", IndooroTokens.Spacing.value16px),
            ("radius.14px", IndooroTokens.Radius.value14px),
            ("radius.28px", IndooroTokens.Radius.value28px),
        ] {
            let value = try token(path)
            XCTAssertEqual(value["unit"] as? String, "px", path)
            XCTAssertEqual(Double(actual), try XCTUnwrap(value["value"] as? Double), path)
        }
    }

    func testGeneratedAppearanceResolvesAgainstExplicitTraits() throws {
        let colors: [(Color, [Double], [Double])] = [
            (IndooroTokens.Color.adminSurface, [1, 1, 1, 1],
             [0.08235294117647059, 0.1450980392156863, 0.1843137254901961, 1]),
            (IndooroTokens.Color.paletteHex102a3b33,
             [16.0 / 255, 42.0 / 255, 59.0 / 255, 0.2],
             [16.0 / 255, 42.0 / 255, 59.0 / 255, 0.2]),
        ]
        for (color, light, dark) in colors {
            for (style, expected) in [(UIUserInterfaceStyle.light, light), (.dark, dark)] {
                let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                XCTAssertTrue(resolved.getRed(&r, green: &g, blue: &b, alpha: &a))
                for (actual, component) in zip([r, g, b, a], expected) {
                    XCTAssertEqual(Double(actual), component, accuracy: 0.000001)
                }
            }
        }
    }

    func testGeneratedRemAndFontMappings() {
        XCTAssertEqual(IndooroTokens.Spacing.value05rem, 8)
        XCTAssertEqual(IndooroTokens.Radius.value075rem, 12)
        XCTAssertEqual(IndooroTokens.FontSize.value1rem, 16)
        XCTAssertEqual(IndooroTokens.FontSize.value12px, 12)
        XCTAssertEqual(IndooroTokens.FontFamily.system, Font.Design.default)
        XCTAssertEqual(IndooroTokens.FontFamily.mono, Font.Design.monospaced)
    }

}
