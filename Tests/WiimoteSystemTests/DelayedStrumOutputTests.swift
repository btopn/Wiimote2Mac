import XCTest
import WiimoteCore
@testable import WiimoteSystem

final class DelayedStrumOutputTests: XCTestCase {
    var output = FakeOutput()
    var scheduled: [(delay: TimeInterval, work: () -> Void)] = []

    func make(delayMs: Int) -> DelayedStrumOutput {
        DelayedStrumOutput(wrapping: output, delayMilliseconds: delayMs, strumKeys: [126, 125],
                           schedule: { [unowned self] delay, work in self.scheduled.append((delay, work)) })
    }

    func testFretKeysPassStraightThrough() {
        let delayed = make(delayMs: 30)
        delayed.post(KeyEvent(keyCode: 0, down: true))
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true)])
        XCTAssertTrue(scheduled.isEmpty)
    }

    func testStrumKeysAreHeldBack() {
        let delayed = make(delayMs: 30)
        delayed.post(KeyEvent(keyCode: 125, down: true))
        XCTAssertEqual(output.events, [], "the strum waits so frets landing just after it are already down")
        XCTAssertEqual(scheduled.count, 1)
        XCTAssertEqual(scheduled[0].delay, 0.030, accuracy: 0.0001)
        scheduled[0].work()
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 125, down: true)])
    }

    func testStrumReleaseIsHeldBackByTheSameAmountSoItsLengthIsUnchanged() {
        let delayed = make(delayMs: 30)
        delayed.post(KeyEvent(keyCode: 126, down: true))
        delayed.post(KeyEvent(keyCode: 126, down: false))
        XCTAssertEqual(scheduled.map(\.delay), [0.030, 0.030])
        scheduled.forEach { $0.work() }
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 126, down: true), KeyEvent(keyCode: 126, down: false)])
    }

    func testAFretThatLandsAfterTheStrumIsSentBeforeIt() {
        let delayed = make(delayMs: 30)
        delayed.post(KeyEvent(keyCode: 125, down: true))        // strum first...
        delayed.post(KeyEvent(keyCode: 38, down: true))         // ...second fret of the chord 20 ms later
        scheduled.forEach { $0.work() }
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 38, down: true), KeyEvent(keyCode: 125, down: true)])
    }

    func testZeroDelayPassesEverythingThrough() {
        let delayed = make(delayMs: 0)
        delayed.post(KeyEvent(keyCode: 125, down: true))
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 125, down: true)])
        XCTAssertTrue(scheduled.isEmpty)
    }
}
