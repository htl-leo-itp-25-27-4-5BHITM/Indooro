import XCTest
@testable import IndooroNavigation
@testable import IndooroPositioning

/// fix-positioning-pipeline-defects D7: measured-power byte of iBeacon frames (spec "iBeacon advertisements expose
/// their measured power"). Frames are synthetic.
final class IBeaconMeasuredPowerTests: XCTestCase {
    private let uuid: [UInt8] = [0x11, 0x11, 0x11, 0x11, 0x22, 0x22, 0x33, 0x33, 0x44, 0x44, 0x55, 0x55, 0x55, 0x55, 0x55, 0x55]

    private func frame(power: UInt8?) -> Data {
        Data([0x4C, 0x00, 0x02, 0x15] + uuid + [0x00, 0x01, 0x00, 0x02] + (power.map { [$0] } ?? []))
    }

    func testFrameWithMeasuredPowerByteC5Is59() throws {
        let parsed = try XCTUnwrap(IBeaconAdvertisement.parse(frame(power: 0xC5)))
        XCTAssertEqual(parsed.identity.major, 1)
        XCTAssertEqual(parsed.identity.minor, 2)
        XCTAssertEqual(parsed.measuredPowerDBm, -59)
        XCTAssertEqual(IBeaconAdvertisement.identity(fromManufacturerData: frame(power: 0xC5)), parsed.identity)
    }

    func testShortFrameOf24BytesIsRejected() {
        XCTAssertEqual(frame(power: nil).count, 24)
        XCTAssertNil(IBeaconAdvertisement.parse(frame(power: nil)))
        XCTAssertNil(IBeaconAdvertisement.identity(fromManufacturerData: frame(power: nil)))
    }

    func testZeroAndMaxBytesAreParsedButFlaggedInvalid() throws {
        for byte: UInt8 in [0x00, 0x7F] {
            let parsed = try XCTUnwrap(IBeaconAdvertisement.parse(frame(power: byte)))
            let value = try XCTUnwrap(parsed.measuredPowerDBm)
            XCTAssertEqual(value, Int(Int8(bitPattern: byte)))
            XCTAssertFalse(ReferenceRSSI.isValidMeasuredPower(value), "byte \(byte) must not be a valid reference")
        }
        XCTAssertTrue(ReferenceRSSI.isValidMeasuredPower(-59))
    }
}
