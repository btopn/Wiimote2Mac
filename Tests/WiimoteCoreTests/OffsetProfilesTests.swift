import XCTest
@testable import WiimoteCore

final class OffsetProfilesTests: XCTestCase {
    let speakers = Offsets(audio: 16, video: -20)
    let airpods = Offsets(audio: 156, video: -20)
    let handTuned = Offsets(audio: 30, video: -10)

    private func both() -> OffsetProfiles {
        var p = OffsetProfiles()
        p.save(speakers, output: "spk", name: "Speakers")
        p.save(airpods, output: "air", name: "AirPods")
        return p
    }

    func testSaysNothingBeforeAnyCalibration() {
        XCTAssertEqual(OffsetProfiles().advice(current: airpods, output: "spk"), .none)
    }

    func testSaysNothingWhenAlreadyRightOrUnreadable() {
        XCTAssertEqual(both().advice(current: speakers, output: "spk"), .none)
        XCTAssertEqual(both().advice(current: nil, output: "spk"), .none)
    }

    func testSwitchesBetweenSavedOutputs() {
        XCTAssertEqual(both().advice(current: airpods, output: "spk"), .switchTo(speakers, safe: true))
    }

    func testOffsetsThePersonSetAreNotSafeToReplace() {
        XCTAssertEqual(both().advice(current: handTuned, output: "spk"), .switchTo(speakers, safe: false))
    }

    func testPointsOutAnUncalibratedOutput() {
        XCTAssertEqual(both().advice(current: speakers, output: "tv"), .notCalibrated)
    }

    func testAdoptsOffsetsChangedInTheGame() {
        var p = both()
        p.adopt(current: handTuned, output: "spk")
        XCTAssertEqual(p.byOutput["spk"]?.offsets, handTuned)
        XCTAssertEqual(p.byOutput["air"]?.offsets, airpods)
    }

    func testDoesNotAdoptAnotherOutputsOffsetsOrAnUncalibratedOutput() {
        var p = both()
        p.adopt(current: airpods, output: "spk")
        p.adopt(current: handTuned, output: "tv")
        XCTAssertEqual(p, both())
    }
}
