import XCTest
@testable import WiimoteSystem

final class TraceRecorderTests: XCTestCase {
    func testKeepsOnlyTheMostRecentEntries() {
        let trace = TraceRecorder(capacity: 3, url: nil, now: { 0 })
        ["a", "b", "c", "d", "e"].forEach(trace.note)
        XCTAssertEqual(trace.lines.map { $0.components(separatedBy: " ").last }, ["c", "d", "e"])
    }

    func testReportGapsAreNotedOnlyWhenLong() {
        var clock = 0.0
        let trace = TraceRecorder(capacity: 10, url: nil, now: { clock })
        trace.reportArrived(); clock = 0.012
        trace.reportArrived(); clock = 0.060
        trace.reportArrived()
        XCTAssertEqual(trace.lines.count, 1)
        XCTAssertTrue(trace.lines[0].hasSuffix("GAP 48 ms"), trace.lines[0])
    }

    func testMainThreadLatenessIsNotedOnlyWhenLong() {
        let trace = TraceRecorder(capacity: 10, url: nil, now: { 0 })
        trace.mainThreadWasLate(byMilliseconds: 3)
        trace.mainThreadWasLate(byMilliseconds: 25)
        XCTAssertEqual(trace.lines.count, 1)
        XCTAssertTrue(trace.lines[0].hasSuffix("HITCH 25 ms"))
    }
}
