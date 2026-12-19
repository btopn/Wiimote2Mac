import XCTest
@testable import WiimoteCore

final class CalibrationTests: XCTestCase {
    let beats = (0..<16).map { 2.0 + Double($0) * 0.6 }

    func testSteadyLateStrumsMeasureTheirLag() throws {
        let strums = beats.enumerated().map { $1 + 0.040 + ($0 % 2 == 0 ? 0.004 : -0.004) }
        let m = try XCTUnwrap(Calibration.measure(beats: beats, strums: strums))
        XCTAssertEqual(m.lagMs, 40, accuracy: 0.01)
        XCTAssertEqual(m.hits, 16)
        XCTAssertEqual(m.beats, 16)
        XCTAssertTrue(m.isSteady)
    }

    func testEarlyStrumsGiveANegativeLag() throws {
        let m = try XCTUnwrap(Calibration.measure(beats: beats, strums: beats.map { $0 - 0.015 }))
        XCTAssertEqual(m.lagMs, -15, accuracy: 0.01)
    }

    func testCountInAndDoubleStrumsAreIgnored() throws {
        var strums = beats.map { $0 + 0.030 }
        strums += [0.2, 0.8, 1.4]                 // count-in, before the first measured beat
        strums.append(beats[5] + 0.300)           // a stray strum halfway between beats
        let m = try XCTUnwrap(Calibration.measure(beats: beats, strums: strums))
        XCTAssertEqual(m.lagMs, 30, accuracy: 0.01)
        XCTAssertEqual(m.hits, 16)
    }

    func testAStalledStrumIsDroppedAsAnOutlier() throws {
        var strums = beats.map { $0 + 0.030 }
        strums[7] += 0.150                        // a Bluetooth stall held this one back
        let m = try XCTUnwrap(Calibration.measure(beats: beats, strums: strums))
        XCTAssertEqual(m.lagMs, 30, accuracy: 0.01)
        XCTAssertEqual(m.hits, 15)
    }

    func testTooFewStrumsGiveNoMeasurement() {
        XCTAssertNil(Calibration.measure(beats: beats, strums: Array(beats.prefix(5))))
        XCTAssertNil(Calibration.measure(beats: beats, strums: []))
    }

    func testScatteredStrumsAreNotSteady() throws {
        let jitter: [Double] = [0.06, -0.05, 0.04, -0.06, 0.05, -0.04, 0.06, -0.05,
                                0.04, -0.06, 0.05, -0.04, 0.06, -0.05, 0.04, -0.06]
        let m = try XCTUnwrap(Calibration.measure(beats: beats, strums: zip(beats, jitter).map(+)))
        XCTAssertFalse(m.isSteady)
    }

    func testMoreStrumsMakeTheAverageMoreCertain() {
        let few = CalibrationMeasurement(lagMs: 0, spreadMs: 33, hits: 9, beats: 24)
        let many = CalibrationMeasurement(lagMs: 0, spreadMs: 33, hits: 24, beats: 24)
        XCTAssertEqual(few.uncertaintyMs, 11, accuracy: 0.01)
        XCTAssertFalse(few.isSteady)
        XCTAssertTrue(many.isSteady)
    }

    // MARK: Clicks

    func testClicksSoundOnlyOnTheBeat() {
        let clicks = ClickPattern(interval: 0.6, countIn: 4, beats: 8)
        func loudest(_ from: Double, _ to: Double) -> Float {
            stride(from: from, to: to, by: 1.0 / 44100).map { abs(clicks.sample(at: $0)) }.max() ?? 0
        }
        XCTAssertEqual(loudest(-0.5, -0.0001), 0)          // nothing before the first beat
        XCTAssertGreaterThan(loudest(0, 0.005), 0.4)
        XCTAssertEqual(loudest(0.05, 0.59), 0)
        XCTAssertGreaterThan(loudest(4.2, 4.205), 0.4)     // the last beat
        XCTAssertEqual(loudest(4.79, 6), 0)                // and then it stops
    }

    func testEndlessClicksKeepGoing() {
        let clicks = ClickPattern(interval: 0.6, countIn: 0, beats: nil)
        let peak = stride(from: 600.0, to: 600.005, by: 1.0 / 44100).map { abs(clicks.sample(at: $0)) }.max()!
        XCTAssertGreaterThan(peak, 0.4)
    }

    // MARK: settings.ini

    let ini = """
    [game]
    practice_delay = 2000

    [offsets]
    video = 0
    audio = 170

    [servers]
    server0 = \n
    """

    func testReadsOffsets() throws {
        let o = try XCTUnwrap(CloneHeroINI.offsets(in: ini))
        XCTAssertEqual(o.audio, 170)
        XCTAssertEqual(o.video, 0)
    }

    func testRewritesOnlyTheOffsets() {
        let out = CloneHeroINI.setting(audio: 42, video: -7, in: ini)
        XCTAssertEqual(out, ini.replacingOccurrences(of: "video = 0", with: "video = -7")
                               .replacingOccurrences(of: "audio = 170", with: "audio = 42"))
    }

    func testKeepsWindowsLineEndings() {
        let crlf = ini.replacingOccurrences(of: "\n", with: "\r\n")
        let out = CloneHeroINI.setting(audio: 5, video: 6, in: crlf)
        XCTAssertFalse(out.replacingOccurrences(of: "\r\n", with: "").contains("\n"))
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.audio, 5)
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.video, 6)
    }

    func testAddsAMissingSection() {
        let out = CloneHeroINI.setting(audio: 12, video: 3, in: "[game]\nfoo = 1\n")
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.audio, 12)
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.video, 3)
        XCTAssertTrue(out.hasPrefix("[game]\nfoo = 1\n"))
    }

    func testAddsMissingKeys() {
        let out = CloneHeroINI.setting(audio: 12, video: 3, in: "[offsets]\naudio = 1\n[x]\n")
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.audio, 12)
        XCTAssertEqual(CloneHeroINI.offsets(in: out)?.video, 3)
    }

    /// Report rates from a real run whose result put the hit window about 125 ms out: the link was
    /// delivering 11 reports a second, so every strum was read late.
    func testSlowLinkIsNotTrusted() {
        XCTAssertFalse(Calibration.linkWasHealthy(reportsPerSecond: [11, 10, 12, 11, 9, 11], minimum: 50))
        XCTAssertFalse(Calibration.linkWasHealthy(reportsPerSecond: [90, 11, 12, 11, 10], minimum: 50))
    }

    func testHealthyLinkWithAMomentaryDipIsTrusted() {
        XCTAssertTrue(Calibration.linkWasHealthy(reportsPerSecond: [88, 91, 30, 85, 90], minimum: 50))
    }

    func testNoReportsIsNotHealthy() {
        XCTAssertFalse(Calibration.linkWasHealthy(reportsPerSecond: [], minimum: 50))
    }
}
