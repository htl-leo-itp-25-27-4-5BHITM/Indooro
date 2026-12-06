import XCTest
@testable import IndooroNavigation
@testable import IndooroPositioning

/// fix-positioning-pipeline-defects D3: the measured-power byte (index 24) of an iBeacon frame.
final class IBeaconMeasuredPowerTests: XCTestCase {
    private func frame(power: UInt8?) -> Data {
        let uuid: [UInt8] = [0x11, 0x11, 0x11, 0x11, 0x22, 0x22, 0x33, 0x33, 0x44, 0x44, 0x55, 0x55, 0x55, 0x55, 0x55, 0x55]
        var bytes: [UInt8] = [0x4C, 0x00, 0x02, 0x15] + uuid + [0x00, 0x01, 0x00, 0x02]
        if let power { bytes.append(power) }
        return Data(bytes)
    }

    func testFrameWithC5GivesMinus59() throws {
        let parsed = try XCTUnwrap(IBeaconAdvertisement.parse(frame(power: 0xC5)))
        XCTAssertEqual(parsed.identity.major, 1)
        XCTAssertEqual(parsed.identity.minor, 2)
        XCTAssertEqual(parsed.measuredPowerDBm, -59)
        XCTAssertEqual(IBeaconAdvertisement.identity(fromManufacturerData: frame(power: 0xC5)), parsed.identity)
    }

    func testShortFrameIsRejected() {
        XCTAssertEqual(frame(power: nil).count, 24)
        XCTAssertNil(IBeaconAdvertisement.parse(frame(power: nil)))
        XCTAssertNil(IBeaconAdvertisement.identity(fromManufacturerData: frame(power: nil)))
    }

    func testZeroAndSevenFAreParsedButInvalidAsReference() throws {
        let zero = try XCTUnwrap(IBeaconAdvertisement.parse(frame(power: 0x00)))
        let high = try XCTUnwrap(IBeaconAdvertisement.parse(frame(power: 0x7F)))
        XCTAssertEqual(zero.measuredPowerDBm, 0)
        XCTAssertEqual(high.measuredPowerDBm, 127)
        XCTAssertFalse(ReferenceRSSI.isValidMeasuredPower(try XCTUnwrap(zero.measuredPowerDBm)))
        XCTAssertFalse(ReferenceRSSI.isValidMeasuredPower(try XCTUnwrap(high.measuredPowerDBm)))
        XCTAssertEqual(
            ReferenceRSSI.select(layout: nil, advertisedByte: zero.measuredPowerDBm, advertisedLevel: nil, default: -72),
            -72
        )
    }
}
