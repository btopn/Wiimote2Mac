import XCTest
@testable import WiimoteCore

final class GuitarStateTests: XCTestCase {
    let rest: [UInt8] = [0xe0, 0xe0, 0xff, 0xf0, 0xff, 0xff]

    func state(_ b4: UInt8, _ b5: UInt8, whammy: UInt8 = 0xf0) -> GuitarState {
        GuitarState(ext: [0xe0, 0xe0, 0xff, whammy, b4, b5])!
    }

    func testRest() {
        XCTAssertEqual(GuitarState(ext: rest),
                       GuitarState(frets: [], strumUp: false, strumDown: false, plus: false, minus: false, whammy: 16))
        XCTAssertEqual(GuitarState(ext: rest), .idle)
    }

    func testStrumFromHardware() {   // raw bytes captured from the real guitar
        XCTAssertTrue(state(0xbf, 0xff).strumDown)
        XCTAssertFalse(state(0xbf, 0xff).strumUp)
        XCTAssertTrue(state(0xff, 0xfe).strumUp)
        XCTAssertFalse(state(0xff, 0xfe).strumDown)
    }

    func testEachFret() {
        XCTAssertEqual(state(0xff, 0xef).frets, [.green])
        XCTAssertEqual(state(0xff, 0xbf).frets, [.red])
        XCTAssertEqual(state(0xff, 0xf7).frets, [.yellow])
        XCTAssertEqual(state(0xff, 0xdf).frets, [.blue])
        XCTAssertEqual(state(0xff, 0x7f).frets, [.orange])
        XCTAssertEqual(state(0xff, 0xa7).frets, [.green, .red, .yellow])
    }

    func testPlusMinusWhammy() {
        XCTAssertTrue(state(0xfb, 0xff).plus)
        XCTAssertFalse(state(0xfb, 0xff).minus)
        XCTAssertTrue(state(0xef, 0xff).minus)
        XCTAssertEqual(state(0xff, 0xff, whammy: 0xfa).whammy, 26)
    }

    func testAcceptsLongerExtensionAndIgnoresTail() {
        XCTAssertEqual(GuitarState(ext: rest + [UInt8](repeating: 0, count: 10)), GuitarState(ext: rest))
    }

    func testShortExtensionReturnsNil() {
        XCTAssertNil(GuitarState(ext: [0xe0, 0xe0, 0xff, 0xf0, 0xff]))
    }
}
