import XCTest
@testable import WiimoteCore

final class PinCodeTests: XCTestCase {
    func testSyncPinFromHostAddress() {
        XCTAssertEqual(PinCode.syncPin(hostAddress: "a4-83-e7-12-34-56"), [0x56, 0x34, 0x12, 0xe7, 0x83, 0xa4])
        XCTAssertEqual(PinCode.syncPin(hostAddress: "A4:83:E7:12:34:56"), [0x56, 0x34, 0x12, 0xe7, 0x83, 0xa4])
    }

    func testSyncPinRejectsMalformedAddresses() {
        XCTAssertNil(PinCode.syncPin(hostAddress: "a4-83"))
        XCTAssertNil(PinCode.syncPin(hostAddress: "zz-83-e7-12-34-56"))
        XCTAssertNil(PinCode.syncPin(hostAddress: "a4-83-e7-12-34-56-11"))
        XCTAssertNil(PinCode.syncPin(hostAddress: "a48-3-e7-12-34-56"))
        XCTAssertNil(PinCode.syncPin(hostAddress: ""))
    }

    func testPackedIsLittleEndian() {
        XCTAssertEqual(PinCode.packed([0x56, 0x34, 0x12, 0xe7, 0x83, 0xa4]), 0xa483e7123456)
        XCTAssertEqual(PinCode.packed([0x01]), 0x01)
        XCTAssertEqual(PinCode.packed([]), 0)
    }

    func testPinWithZeroByteIsNotDeliverable() {
        // macOS carries the PIN as a number; a zero byte at the end is indistinguishable from a shorter PIN.
        XCTAssertFalse(PinCode.isDeliverable([0x83, 0x2d, 0x80, 0x44, 0x24, 0x00]))
        XCTAssertTrue(PinCode.isDeliverable([0x56, 0x34, 0x12, 0xe7, 0x83, 0xa4]))
    }
}
