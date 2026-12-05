import XCTest
@testable import WiimoteCore

final class TiltDetectorTests: XCTestCase {
    func feed(_ d: inout TiltDetector, y: UInt8, times: Int = 60) -> Bool {
        var result = false
        for _ in 0..<times { result = d.update(Accel(x: 128, y: y, z: 128)) }
        return result
    }

    func testHysteresisRisingAxis() {
        var d = TiltDetector(axis: .y, onThreshold: 150, offThreshold: 140, smoothing: 1)
        XCTAssertFalse(d.update(Accel(x: 0, y: 149, z: 0)))
        XCTAssertTrue(d.update(Accel(x: 0, y: 150, z: 0)))
        XCTAssertTrue(d.update(Accel(x: 0, y: 141, z: 0)), "between the thresholds it stays on")
        XCTAssertFalse(d.update(Accel(x: 0, y: 140, z: 0)))
        XCTAssertFalse(d.update(Accel(x: 0, y: 149, z: 0)), "between the thresholds it stays off")
    }

    func testInvertedAxis() {
        var d = TiltDetector(axis: .y, onThreshold: 104, offThreshold: 107, smoothing: 1)
        XCTAssertFalse(d.update(Accel(x: 0, y: 105, z: 0)))
        XCTAssertTrue(d.update(Accel(x: 0, y: 104, z: 0)))
        XCTAssertTrue(d.update(Accel(x: 0, y: 106, z: 0)))
        XCTAssertFalse(d.update(Accel(x: 0, y: 107, z: 0)))
    }

    func testUsesTheChosenAxis() {
        var d = TiltDetector(axis: .x, onThreshold: 150, offThreshold: 140, smoothing: 1)
        XCTAssertFalse(d.update(Accel(x: 100, y: 255, z: 255)))
        XCTAssertTrue(d.update(Accel(x: 150, y: 0, z: 0)))
    }

    func testSmoothingIgnoresASingleSpike() {
        var d = TiltDetector.guitar
        XCTAssertFalse(feed(&d, y: 115))
        XCTAssertFalse(d.update(Accel(x: 128, y: 60, z: 128)), "one jolt from strumming is not a tilt")
        XCTAssertFalse(feed(&d, y: 115))
        XCTAssertTrue(feed(&d, y: 96), "held raised, it turns on")
        XCTAssertFalse(feed(&d, y: 115))
    }

    func testFixtureTilt() throws {
        let sections = try Fixture.load("guitar")
        var d = TiltDetector.guitar
        var onDuring: [String: Bool] = [:]
        var last = false
        for section in sections {
            for report in section.reports {
                if case let .data(_, accel?, _) = report {
                    last = d.update(accel)
                    if last { onDuring[section.label] = true }
                }
            }
        }
        XCTAssertEqual(onDuring["neck raised"], true, "raising the neck must register")
        let playing = sections.map(\.label).filter { !["neck raised", "flat again"].contains($0) }
        for label in playing { XCTAssertNil(onDuring[label], "tilt fired while playing '\(label)'") }
        XCTAssertFalse(last, "back in playing position it must be off")
    }

    // MARK: The guitar's detector follows how the person holds it

    func testHoldingTheGuitarUprightIsNotATilt() {
        // Seen on hardware: with fixed thresholds, a player whose normal position read "raised"
        // had the star-power key held down for minutes on end.
        var d = TiltDetector.guitar
        for _ in 0..<900 { XCTAssertFalse(d.update(Accel(x: 128, y: 96, z: 128))) }
    }

    func testRaisingTheNeckFromAnyRestingPositionIsATilt() {
        for resting: UInt8 in [96, 110, 125] {
            var d = TiltDetector.guitar
            XCTAssertFalse(feed(&d, y: resting, times: 200))
            XCTAssertTrue(feed(&d, y: resting - 18, times: 40), "resting \(resting)")
            XCTAssertFalse(feed(&d, y: resting, times: 60), "resting \(resting)")
        }
    }

    func testSlowlyShiftingPositionIsNotATilt() {
        var d = TiltDetector.guitar
        var y = 120.0
        for _ in 0..<2700 {                     // 30 seconds drifting by 24 counts
            y -= 24.0 / 2700
            XCTAssertFalse(d.update(Accel(x: 128, y: UInt8(y.rounded()), z: 128)))
        }
    }

    func testARaiseThatIsHeldLetsGoByItself() {
        var d = TiltDetector.guitar
        _ = feed(&d, y: 115, times: 200)
        XCTAssertTrue(feed(&d, y: 97, times: 40))
        XCTAssertFalse(feed(&d, y: 97, times: 1800), "after 20 s in the new position, that position is normal")
    }
}
