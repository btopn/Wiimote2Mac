import XCTest
@testable import WiimoteCore

final class ConnectionSequencerTests: XCTestCase {
    let guitarID: [UInt8] = [0x00, 0x00, 0xa4, 0x20, 0x01, 0x03]
    let statusWithExt = InputReport.status(buttons: [], extensionConnected: true, battery: 0xc9)
    let statusNoExt = InputReport.status(buttons: [], extensionConnected: false, battery: 0x50)
    let ack = InputReport.ack(report: 0x16, error: 0)

    func streamingGuitar() -> ConnectionSequencer {
        var s = ConnectionSequencer()
        _ = s.start()
        _ = s.handle(statusWithExt)
        _ = s.handle(ack)
        _ = s.handle(ack)
        _ = s.handle(.readData(error: 0, offset: 0x00fa, data: guitarID))
        return s
    }

    func testStartRequestsStatus() {
        var s = ConnectionSequencer()
        XCTAssertEqual(s.phase, .idle)
        XCTAssertEqual(s.start(), [OutputReport.leds(0x10), OutputReport.statusRequest()])
        XCTAssertEqual(s.phase, .awaitingStatus)
    }

    func testGuitarHandshake() {
        var s = ConnectionSequencer()
        _ = s.start()
        XCTAssertEqual(s.handle(statusWithExt), [OutputReport.writeExtensionRegister(offset: 0xf0, value: 0x55)])
        XCTAssertEqual(s.battery, 0xc9)
        XCTAssertEqual(s.handle(ack), [OutputReport.writeExtensionRegister(offset: 0xfb, value: 0x00)])
        XCTAssertEqual(s.handle(ack), [OutputReport.readExtensionID()])
        XCTAssertEqual(s.handle(.readData(error: 0, offset: 0x00fa, data: guitarID)),
                       [OutputReport.setMode(0x35, continuous: true)])
        XCTAssertEqual(s.ext, .guitar)
        XCTAssertEqual(s.phase, .streaming)
    }

    func testNoExtensionStreamsCoreButtons() {
        var s = ConnectionSequencer()
        _ = s.start()
        XCTAssertEqual(s.handle(statusNoExt), [OutputReport.setMode(0x31, continuous: true)])
        XCTAssertEqual(s.ext, ExtensionKind.none)
        XCTAssertEqual(s.phase, .streaming)
    }

    func testUnknownExtensionStreamsWithoutGuitar() {
        var s = ConnectionSequencer()
        _ = s.start()
        _ = s.handle(statusWithExt)
        _ = s.handle(ack)
        _ = s.handle(ack)
        XCTAssertEqual(s.handle(.readData(error: 0, offset: 0x00fa, data: [0x00, 0x00, 0xa4, 0x20, 0x00, 0x00])),
                       [OutputReport.setMode(0x35, continuous: true)])
        XCTAssertEqual(s.ext, .unsupported)
        XCTAssertEqual(s.phase, .streaming)
    }

    func testHotUnplugWhileStreaming() {
        var s = streamingGuitar()
        XCTAssertEqual(s.handle(statusNoExt), [OutputReport.setMode(0x31, continuous: true)])
        XCTAssertEqual(s.ext, ExtensionKind.none)
        XCTAssertEqual(s.battery, 0x50)
    }

    func testHotPlugWhileStreamingRestartsHandshake() {
        var s = ConnectionSequencer()
        _ = s.start()
        _ = s.handle(statusNoExt)
        XCTAssertEqual(s.handle(statusWithExt), [OutputReport.writeExtensionRegister(offset: 0xf0, value: 0x55)])
        XCTAssertEqual(s.phase, .unlocking1)
        XCTAssertEqual(s.ext, ExtensionKind.none, "not a guitar until the ID has been read")
    }

    func testAckErrorRestartsFromStatus() {
        var s = ConnectionSequencer()
        _ = s.start()
        _ = s.handle(statusWithExt)
        XCTAssertEqual(s.handle(.ack(report: 0x16, error: 7)), [OutputReport.statusRequest()])
        XCTAssertEqual(s.phase, .awaitingStatus)
    }

    func testReadErrorRestartsFromStatus() {
        var s = ConnectionSequencer()
        _ = s.start()
        _ = s.handle(statusWithExt)
        _ = s.handle(ack)
        _ = s.handle(ack)
        XCTAssertEqual(s.handle(.readData(error: 8, offset: 0x00fa, data: [0])), [OutputReport.statusRequest()])
        XCTAssertEqual(s.phase, .awaitingStatus)
    }

    func testDataReportsProduceNoOutput() {
        var s = streamingGuitar()
        XCTAssertEqual(s.handle(.data(buttons: [], accel: nil, ext: [])), [])
        XCTAssertEqual(s.phase, .streaming)
        XCTAssertEqual(s.ext, .guitar)
    }

    func testStrayAckWhileStreamingIsIgnored() {
        var s = streamingGuitar()
        XCTAssertEqual(s.handle(.ack(report: 0x12, error: 0)), [])
        XCTAssertEqual(s.phase, .streaming)
    }
}
