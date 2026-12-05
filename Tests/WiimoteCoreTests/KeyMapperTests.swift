import XCTest
@testable import WiimoteCore

final class KeyMapperTests: XCTestCase {
    func snap(frets: Frets = [], strumUp: Bool = false, strumDown: Bool = false, plus: Bool = false,
              minus: Bool = false, whammy: UInt8 = 16, tilt: Bool = false) -> ControllerSnapshot {
        ControllerSnapshot(guitar: GuitarState(frets: frets, strumUp: strumUp, strumDown: strumDown,
                                               plus: plus, minus: minus, whammy: whammy), tilt: tilt)
    }
    func down(_ code: UInt16) -> KeyEvent { KeyEvent(keyCode: code, down: true) }
    func up(_ code: UInt16) -> KeyEvent { KeyEvent(keyCode: code, down: false) }

    func testStandardBindingsMatchCloneHeroDefaults() {
        // Clone Hero 1.1's out-of-the-box keyboard controls (read from its saved Rewired map):
        // frets A S J K L, strum up/down arrows, Return, H, Space, semicolon. Matching them means
        // nobody has to bind anything.
        let b = KeyBindings.standard
        XCTAssertEqual([b.green, b.red, b.yellow, b.blue, b.orange], [0, 1, 38, 40, 37])
        XCTAssertEqual([b.strumUp, b.strumDown], [126, 125])
        XCTAssertEqual(b.plus, 36)
        XCTAssertEqual(Set([b.minus, b.tilt, b.whammy]), [4, 49, 41])
        let all = [b.green, b.red, b.yellow, b.blue, b.orange, b.strumUp, b.strumDown, b.plus, b.minus, b.whammy, b.tilt]
        XCTAssertEqual(Set(all).count, all.count, "bindings must be distinct")
    }

    func testPressAndReleaseGreen() {
        var m = KeyMapper()
        XCTAssertEqual(m.update(snap(frets: [.green])), [down(0)])
        XCTAssertEqual(m.update(snap()), [up(0)])
    }

    func testNoEventsWhenUnchanged() {
        var m = KeyMapper()
        _ = m.update(snap(frets: [.red]))
        XCTAssertEqual(m.update(snap(frets: [.red])), [])
        XCTAssertEqual(m.update(snap(frets: [.red], whammy: 17)), [])
    }

    func testChordProducesOneEventPerFret() {
        var m = KeyMapper()
        XCTAssertEqual(Set(m.update(snap(frets: [.green, .red, .orange])).map(\.keyCode)), [0, 1, 37])
        XCTAssertEqual(m.update(snap(frets: [.green, .orange])), [up(1)])
    }

    func testStrumPlusMinusTiltKeys() {
        let b = KeyBindings.standard
        var m = KeyMapper()
        XCTAssertEqual(m.update(snap(strumUp: true)), [down(b.strumUp)])
        XCTAssertEqual(m.update(snap(strumDown: true)), [up(b.strumUp), down(b.strumDown)])
        XCTAssertEqual(m.update(snap(plus: true)), [up(b.strumDown), down(b.plus)])
        XCTAssertEqual(m.update(snap(minus: true)), [up(b.plus), down(b.minus)])
        XCTAssertEqual(m.update(snap(tilt: true)), [up(b.minus), down(b.tilt)])
    }

    func testReleasesComeBeforePresses() {
        var m = KeyMapper()
        _ = m.update(snap(frets: [.green]))
        XCTAssertEqual(m.update(snap(frets: [.red])), [up(0), down(1)])
    }

    func testWhammyHysteresis() {
        var m = KeyMapper()
        XCTAssertEqual(m.update(snap(whammy: 16)), [])
        XCTAssertEqual(m.update(snap(whammy: 19)), [])
        XCTAssertEqual(m.update(snap(whammy: 20)), [down(KeyBindings.standard.whammy)])
        XCTAssertEqual(m.update(snap(whammy: 19)), [])
        XCTAssertEqual(m.update(snap(whammy: 18)), [up(KeyBindings.standard.whammy)])
    }

    func testDisconnectReleasesAllHeldKeys() {
        var m = KeyMapper()
        _ = m.update(snap(frets: [.green, .red], strumDown: true, whammy: 26, tilt: true))
        let released = m.update(nil)
        XCTAssertEqual(released.count, 5)
        XCTAssertTrue(released.allSatisfy { !$0.down })
        XCTAssertEqual(Set(released.map(\.keyCode)), [0, 1, KeyBindings.standard.strumDown, KeyBindings.standard.whammy, KeyBindings.standard.tilt])
        XCTAssertEqual(m.update(nil), [])
    }

    func testWhammyStateResetsOnDisconnect() {
        var m = KeyMapper()
        _ = m.update(snap(whammy: 26))
        _ = m.update(nil)
        XCTAssertEqual(m.update(snap(whammy: 19)), [], "19 is inside the hysteresis band and must not count as held")
    }

    func testNilSnapshotSendsNothingWhenIdle() {
        var m = KeyMapper()
        XCTAssertEqual(m.update(nil), [])
    }

    func testCustomBindings() {
        var b = KeyBindings.standard
        b.green = 12
        var m = KeyMapper(bindings: b)
        XCTAssertEqual(m.update(snap(frets: [.green])), [down(12)])
    }
}
