import XCTest
@testable import WiimoteCore

final class ReportsTests: XCTestCase {
    func testOutputReports() {
        XCTAssertEqual(OutputReport.leds(0x10), [0x11, 0x10])
        XCTAssertEqual(OutputReport.statusRequest(), [0x15, 0x00])
        XCTAssertEqual(OutputReport.writeExtensionRegister(offset: 0xf0, value: 0x55),
                       [0x16, 0x04, 0xa4, 0x00, 0xf0, 0x01, 0x55] + [UInt8](repeating: 0, count: 15))
        XCTAssertEqual(OutputReport.readExtensionID(), [0x17, 0x04, 0xa4, 0x00, 0xfa, 0x00, 0x06])
        XCTAssertEqual(OutputReport.setMode(0x35, continuous: true), [0x12, 0x04, 0x35])
        XCTAssertEqual(OutputReport.setMode(0x31, continuous: false), [0x12, 0x00, 0x31])
    }

    func testParseStatus() {
        XCTAssertEqual(InputReport.parse([0x20, 0x00, 0x00, 0x12, 0x00, 0x00, 0xc9]),
                       .status(buttons: [], extensionConnected: true, battery: 0xc9))
        XCTAssertEqual(InputReport.parse([0x20, 0x00, 0x00, 0x10, 0x00, 0x00, 0x50]),
                       .status(buttons: [], extensionConnected: false, battery: 0x50))
    }

    func testParseAckAndRead() {
        XCTAssertEqual(InputReport.parse([0x22, 0x00, 0x00, 0x16, 0x00]), .ack(report: 0x16, error: 0))
        let read: [UInt8] = [0x21, 0x00, 0x00, 0x50, 0x00, 0xfa, 0x00, 0x00, 0xa4, 0x20, 0x01, 0x03] + [UInt8](repeating: 0, count: 10)
        XCTAssertEqual(InputReport.parse(read), .readData(error: 0, offset: 0x00fa, data: [0x00, 0x00, 0xa4, 0x20, 0x01, 0x03]))
    }

    func testParseData() {
        XCTAssertEqual(InputReport.parse([0x32, 0x00, 0x00, 0xe0, 0xe0, 0xff, 0xf0, 0xff, 0xff, 0x00, 0x00]),
                       .data(buttons: [], accel: nil, ext: [0xe0, 0xe0, 0xff, 0xf0, 0xff, 0xff, 0x00, 0x00]))
        let r35: [UInt8] = [0x35, 0x00, 0x08, 0x80, 0x81, 0x9a] + [UInt8](repeating: 0xff, count: 16)
        XCTAssertEqual(InputReport.parse(r35),
                       .data(buttons: [.a], accel: Accel(x: 0x80, y: 0x81, z: 0x9a), ext: [UInt8](repeating: 0xff, count: 16)))
        XCTAssertEqual(InputReport.parse([0x31, 0x10, 0x10, 0x80, 0x80, 0x80]),
                       .data(buttons: [.plus, .minus], accel: Accel(x: 0x80, y: 0x80, z: 0x80), ext: []))
        XCTAssertEqual(InputReport.parse([0x30, 0x01, 0x80]), .data(buttons: [.left, .home], accel: nil, ext: []))
    }

    func testShortAndUnknownReportsReturnNil() {
        let cases: [[UInt8]] = [[], [0x20], [0x20, 0, 0, 0x12], [0x35, 0, 0, 1, 2], [0x21, 0, 0], [0x99, 1, 2, 3]]
        for bytes in cases { XCTAssertNil(InputReport.parse(bytes), "\(bytes)") }
    }
}
