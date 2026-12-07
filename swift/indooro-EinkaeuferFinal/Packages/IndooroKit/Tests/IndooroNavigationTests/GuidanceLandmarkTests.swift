import IndooroModels
import XCTest
#if canImport(simd)
import simd
#endif
import IndooroNavigationTestKit
@testable import IndooroNavigation

/// Requirement "Legs may carry an area name from labelled shelves".
final class GuidanceLandmarkTests: XCTestCase {
    private let rightTurn: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(10, 0), SIMD2(10, 5)]

    private func element(
        type: String, label: String?, x: Double = 0, y: Double = 0, width: Double? = nil, height: Double? = nil,
        rotation: Double? = nil
    ) throws -> LayoutElement {
        var json: [String: Any] = ["id": 1, "type": type, "x": x, "y": y]
        if let label { json["label"] = label }
        if let width { json["width"] = width }
        if let height { json["height"] = height }
        if let rotation { json["rotation"] = rotation }
        return try JSONDecoder().decode(LayoutElement.self, from: JSONSerialization.data(withJSONObject: json))
    }

    private func instruction(landmarks: [GuidanceLandmark], progress: Float) -> GuidanceInstruction {
        GuidanceRoute.make(polyline: rightTurn, stopTitle: nil, landmarks: landmarks, config: .default)
            .instruction(atProgress: progress, positionTrusted: true, config: .default)
    }

    func testLabelledShelfNextToTheLeg() {
        let landmarks = [GuidanceLandmark(name: "Backmittel", point: SIMD2(5, 2))]
        XCTAssertEqual(instruction(landmarks: landmarks, progress: 0).detailText, "Entlang „Backmittel“")
        XCTAssertNil(instruction(landmarks: landmarks, progress: 6).detailText)
    }

    func testLandmarkTooFar() {
        let landmarks = [GuidanceLandmark(name: "Backmittel", point: SIMD2(5, 3))]
        XCTAssertNil(instruction(landmarks: landmarks, progress: 0).detailText)
    }

    func testPlaceholderAndUnlabelledElementsAreIgnored() throws {
        let elements = [
            try element(type: "shelf", label: "Leer"),
            try element(type: "shelf", label: "  leer "),
            try element(type: "shelf", label: nil),
            try element(type: "shelf", label: "  "),
            try element(type: "beacon", label: "Backmittel"),
            try element(type: "entrance", label: "Backmittel"),
        ]
        XCTAssertTrue(GuidanceLandmark.landmarks(from: elements, config: .default).isEmpty)
    }

    func testCoolerAndFreezerCountAndLabelIsTrimmed() throws {
        let elements = [
            try element(type: "cooler", label: " Milch ", x: 1, y: 1),
            try element(type: "freezer", label: "Tiefkühl", x: 2, y: 2),
        ]
        let result = GuidanceLandmark.landmarks(from: elements, config: .default)
        XCTAssertEqual(result.map(\.name), ["Milch", "Tiefkühl"])
    }

    func testTieBetweenTwoLandmarksPicksSmallerName() {
        let a = GuidanceLandmark(name: "Konserven", point: SIMD2(5, 2))
        let b = GuidanceLandmark(name: "Backmittel", point: SIMD2(5, -2))
        for order in [[a, b], [b, a]] {
            XCTAssertEqual(instruction(landmarks: order, progress: 0).detailText, "Entlang „Backmittel“")
        }
    }

    func testNearestLandmarkWinsOverFarther() {
        let near = GuidanceLandmark(name: "Nah", point: SIMD2(5, 1))
        let far = GuidanceLandmark(name: "Ähm", point: SIMD2(5, 2))
        XCTAssertEqual(instruction(landmarks: [far, near], progress: 0).detailText, "Entlang „Nah“")
    }

    func testRotatedShelfCentre() throws {
        let shelf = try element(type: "shelf", label: "Öle & Essig", x: 4, y: 1, width: 2, height: 2, rotation: 90)
        let result = GuidanceLandmark.landmarks(from: [shelf], config: .default)
        XCTAssertEqual(result.count, 1)
        assertClose(result[0].point, SIMD2<Float>(5, 2), accuracy: 1e-4)
    }

    func testMissingSizeCountsAsOne() throws {
        let shelf = try element(type: "shelf", label: "X", x: 4, y: 1)
        assertClose(GuidanceLandmark.landmarks(from: [shelf]).map(\.point)[0], SIMD2<Float>(4.5, 1.5), accuracy: 1e-4)
    }

    func testShortLegGetsNoName() {
        let landmarks = [GuidanceLandmark(name: "Backmittel", point: SIMD2(1.5, 1))]
        let route = GuidanceRoute.make(
            polyline: [SIMD2(0, 0), SIMD2(2.5, 0), SIMD2(2.5, 20)], stopTitle: nil, landmarks: landmarks, config: .default
        )
        XCTAssertNil(route.steps[0].legAreaName)
    }

    func testDemoLayoutHasBackmittelAndNoPlaceholder() throws {
        let layout = try TestLayouts.demoSupermarket(beaconSpacing: 8)
        let names = GuidanceLandmark.landmarks(from: layout.elements, config: .default).map(\.name)
        XCTAssertTrue(names.contains("Backmittel"))
        XCTAssertFalse(names.contains { $0.lowercased() == "leer" })
    }
}
