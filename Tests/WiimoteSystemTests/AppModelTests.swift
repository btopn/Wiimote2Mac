import XCTest
import WiimoteCore
@testable import WiimoteSystem

final class FakeTransport: WiimoteTransport {
    var onAttach: (() -> Void)?
    var onDetach: (() -> Void)?
    var onReport: (([UInt8]) -> Void)?
    var sent: [[UInt8]] = []
    var started = false
    func start() { started = true }
    func send(_ report: [UInt8]) { sent.append(report) }
    var disconnectCalls = 0
    func disconnect() { disconnectCalls += 1 }
}

final class FakeOutput: KeyOutput {
    var events: [KeyEvent] = []
    func post(_ event: KeyEvent) { events.append(event) }
}

final class FakePairing: PairingControlling {
    var onState: ((Pairing.State) -> Void)?
    var startCalls = 0, cancelCalls = 0, resetCalls = 0, scrubCalls = 0
    func scrubScan() { scrubCalls += 1 }
    var failures: [String] = []
    func start() { startCalls += 1; onState?(.scanning) }
    func cancel() { cancelCalls += 1 }
    func reset() { resetCalls += 1; onState?(.idle) }
    func fail(_ message: String) { failures.append(message); onState?(.failed(message)) }
}

final class AppModelTests: XCTestCase {
    var pairing = FakePairing()
    var transport = FakeTransport()
    var output = FakeOutput()
    var granted = true
    /// When set, UI work is queued here instead of running at once, to stand in for a busy main thread.
    var deferredUI: [() -> Void]?
    lazy var model = AppModel(transport: transport, output: output, accessibilityCheck: { [unowned self] in self.granted },
                              makePairing: { [unowned self] in self.pairing },
                              ui: { [unowned self] work in
                                  if self.deferredUI != nil { self.deferredUI!.append(work) } else { work() }
                              })

    let status: [UInt8] = [0x20, 0x00, 0x00, 0x12, 0x00, 0x00, 0xc9]
    let statusNoExt: [UInt8] = [0x20, 0x00, 0x00, 0x10, 0x00, 0x00, 0x50]
    let ack: [UInt8] = [0x22, 0x00, 0x00, 0x16, 0x00]
    func idRead(_ id: [UInt8]) -> [UInt8] { [0x21, 0x00, 0x00, 0x50, 0x00, 0xfa] + id + [UInt8](repeating: 0, count: 10) }
    let guitarID: [UInt8] = [0x00, 0x00, 0xa4, 0x20, 0x01, 0x03]

    /// A 0x35 report: core button bytes, accelerometer (y controls tilt), six guitar bytes.
    func guitarReport(b4: UInt8 = 0xff, b5: UInt8 = 0xff, whammy: UInt8 = 0xf0, y: UInt8 = 115, core: (UInt8, UInt8) = (0, 0)) -> [UInt8] {
        [0x35, core.0, core.1, 140, y, 128, 0xe0, 0xe0, 0xff, whammy, b4, b5] + [UInt8](repeating: 0, count: 10)
    }

    func connectGuitar(id: [UInt8]? = nil) {
        _ = model
        transport.onAttach?()
        transport.onReport?(status)
        transport.onReport?(ack)
        transport.onReport?(ack)
        transport.onReport?(idRead(id ?? guitarID))
    }

    func testStartsTransportAndBeginsHandshakeOnAttach() {
        _ = model
        XCTAssertTrue(transport.started)
        XCTAssertEqual(model.connection, .noWiimote)
        transport.onAttach?()
        XCTAssertEqual(transport.sent, [[0x11, 0x10], [0x15, 0x00]])
    }

    func testGuitarHandshakeReachesGuitarState() {
        connectGuitar()
        XCTAssertEqual(model.connection, .guitar)
        XCTAssertEqual(transport.sent.last, [0x12, 0x04, 0x35])
        XCTAssertEqual(model.batteryPercent, 100)
    }

    func testFretPressPostsKeyAndPublishesState() {
        connectGuitar()
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true)])
        XCTAssertEqual(model.guitar.frets, [.green])
        transport.onReport?(guitarReport())
        XCTAssertEqual(output.events.last, KeyEvent(keyCode: 0, down: false))
        XCTAssertEqual(model.guitar.frets, [])
    }

    func testTiltPostsTiltKey() {
        connectGuitar()
        for _ in 0..<100 { transport.onReport?(guitarReport(y: 115)) }     // normal playing position
        XCTAssertFalse(model.tilt)
        for _ in 0..<60 { transport.onReport?(guitarReport(y: 95)) }       // neck raised
        XCTAssertTrue(model.tilt)
        XCTAssertEqual(output.events, [KeyEvent(keyCode: KeyBindings.standard.tilt, down: true)])
    }

    func testDetachReleasesHeldKeys() {
        connectGuitar()
        transport.onReport?(guitarReport(b4: 0xbf, b5: 0xaf))     // green + red + strum down
        output.events.removeAll()
        transport.onDetach?()
        XCTAssertEqual(model.connection, .noWiimote)
        XCTAssertEqual(output.events.count, 3)
        XCTAssertTrue(output.events.allSatisfy { !$0.down })
        XCTAssertEqual(model.guitar, .idle)
        XCTAssertNil(model.batteryPercent)
    }

    func testDisconnectReleasesHeldKeysAndDropsTheLink() {
        connectGuitar()
        transport.onReport?(guitarReport(b4: 0xbf, b5: 0xaf))     // green + red + strum down
        output.events.removeAll()
        model.disconnect()
        XCTAssertEqual(transport.disconnectCalls, 1)
        XCTAssertEqual(output.events.count, 3)
        XCTAssertTrue(output.events.allSatisfy { !$0.down })
        XCTAssertEqual(model.guitar, .idle)
    }

    func testDisconnectWithNoWiimoteDoesNothing() {
        model.disconnect()
        XCTAssertEqual(transport.disconnectCalls, 0)
    }

    func testUnpluggingGuitarReleasesHeldKeys() {
        connectGuitar()
        transport.onReport?(guitarReport(b5: 0xef))
        output.events.removeAll()
        transport.onReport?(statusNoExt)
        XCTAssertEqual(model.connection, .wiimote)
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: false)])
        XCTAssertEqual(model.guitar, .idle)
    }

    func testBareWiimotePublishesButtonsButSendsNoKeys() {
        _ = model
        transport.onAttach?()
        transport.onReport?(statusNoExt)
        XCTAssertEqual(model.connection, .wiimote)
        XCTAssertEqual(model.batteryPercent, 40)
        transport.onReport?([0x31, 0x00, 0x08, 128, 128, 128])
        XCTAssertEqual(model.buttons, [.a])
        XCTAssertEqual(output.events, [])
    }

    func testUnsupportedAccessorySendsNoKeys() {
        connectGuitar(id: [0x00, 0x00, 0xa4, 0x20, 0x00, 0x00])
        XCTAssertEqual(model.connection, .unsupportedAccessory)
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [])
        XCTAssertEqual(model.guitar, .idle)
    }

    func testGarbageReportsAreIgnored() {
        connectGuitar()
        let sentBefore = transport.sent.count
        transport.onReport?([])
        transport.onReport?([0x35, 0x00])
        transport.onReport?([0x99, 1, 2, 3, 4])
        XCTAssertEqual(model.connection, .guitar)
        XCTAssertEqual(output.events, [])
        XCTAssertEqual(transport.sent.count, sentBefore)
    }

    func testKeysAreStillComputedWithoutAccessibilityButFlagIsPublished() {
        granted = false
        connectGuitar()
        model.refreshAccessibility()
        XCTAssertFalse(model.accessibilityGranted)
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(model.guitar.frets, [.green], "the panel keeps animating so the person can see it works")
    }

    func testBatteryPercent() {
        XCTAssertEqual(AppModel.batteryPercent(raw: 0xc9), 100)
        XCTAssertEqual(AppModel.batteryPercent(raw: 100), 50)
        XCTAssertEqual(AppModel.batteryPercent(raw: 0), 0)
    }

    // MARK: Pairing state

    func testAttachResetsPairingSoTheNextDisconnectOffersPairAgain() {
        model.pair()
        pairing.onState?(.done)
        XCTAssertEqual(model.pairing, .done)
        transport.onAttach?()
        XCTAssertEqual(pairing.resetCalls, 1)
        XCTAssertEqual(model.pairing, .idle)
    }

    func testAttachDuringScanStopsTheScan() {
        model.pair()
        XCTAssertEqual(model.pairing, .scanning)
        transport.onAttach?()
        XCTAssertEqual(pairing.resetCalls, 1, "a scan left running cuts the report rate to a third")
    }

    func testPairedButNeverAttachedFailsAfterFifteenSeconds() {
        model.pair()
        pairing.onState?(.done)
        for _ in 0..<14 { model.tick() }
        XCTAssertEqual(pairing.failures, [])
        model.tick()
        XCTAssertEqual(pairing.failures, ["Paired, but the Wiimote didn't connect. Press the sync button and try again."])
        XCTAssertEqual(model.pairing, .failed("Paired, but the Wiimote didn't connect. Press the sync button and try again."))
    }

    // MARK: Once-a-second housekeeping

    func testTickRestartsAHandshakeThatStalled() {
        _ = model
        transport.onAttach?()
        transport.sent.removeAll()
        model.tick()
        model.tick()
        XCTAssertEqual(transport.sent, [[0x11, 0x10], [0x15, 0x00]], "a lost reply must not leave the panel dead")
    }

    func testTickLeavesAStreamingConnectionAlone() {
        connectGuitar()
        transport.sent.removeAll()
        for _ in 0..<3 { transport.onReport?(guitarReport()); model.tick() }
        XCTAssertEqual(transport.sent, [])
    }

    func testKeysAreReleasedWhenReportsStopArriving() {
        connectGuitar()
        transport.onReport?(guitarReport(b5: 0xef))
        model.tick()                                    // reports arrived during this second
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true)])
        model.tick()                                    // a full second of silence: the link is dead
        XCTAssertEqual(output.events.last, KeyEvent(keyCode: 0, down: false))
        XCTAssertEqual(model.guitar, .idle)
    }

    func testTickRefreshesAccessibility() {
        _ = model
        XCTAssertTrue(model.accessibilityGranted)
        granted = false
        model.tick()
        XCTAssertFalse(model.accessibilityGranted)
    }

    func testTickPublishesReportRate() {
        connectGuitar()
        for _ in 0..<5 { transport.onReport?(guitarReport()) }
        model.tick()
        XCTAssertEqual(model.reportsPerSecond, 9)       // 4 handshake reports + 5 data reports
    }

    // MARK: Panel open

    func testNoKeysAreSentWhileThePanelIsOpen() {
        // With the panel open the person is looking at the drawing, and whatever app is behind it
        // would otherwise get typed into.
        connectGuitar()
        model.panelIsOpen = true
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [])
        XCTAssertEqual(model.guitar.frets, [.green], "the drawing still shows the press")
    }

    func testOpeningThePanelReleasesHeldKeys() {
        connectGuitar()
        transport.onReport?(guitarReport(b5: 0xef))
        model.panelIsOpen = true
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true), KeyEvent(keyCode: 0, down: false)])
    }

    func testClosingThePanelResumesKeys() {
        connectGuitar()
        model.panelIsOpen = true
        transport.onReport?(guitarReport(b5: 0xef))
        model.panelIsOpen = false
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true)], "a fret still held when the panel closes starts counting again")
    }

    func testNoKeysAreSentWhileCalibrating() {
        connectGuitar()
        model.calibrationIsOpen = true
        transport.onReport?(guitarReport(b4: 0xbf))
        XCTAssertEqual(output.events, [])
    }

    func testKeysStayPausedUntilBothPanelAndCalibrationClose() {
        connectGuitar()
        model.panelIsOpen = true
        model.calibrationIsOpen = true
        model.panelIsOpen = false
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [])
        model.calibrationIsOpen = false
        transport.onReport?(guitarReport(b5: 0xef))
        XCTAssertEqual(output.events, [KeyEvent(keyCode: 0, down: true)])
    }

    func testStrumHandlerFiresOncePerStrumPress() {
        connectGuitar()
        var strums: [Double] = []
        model.onStrum { strums.append($0) }
        transport.onReport?(guitarReport(b4: 0xbf))     // strum down
        transport.onReport?(guitarReport(b4: 0xbf))     // still held
        transport.onReport?(guitarReport())             // released
        transport.onReport?(guitarReport(b5: 0xfe))     // strum up
        transport.onReport?(guitarReport(b5: 0xee))     // fret pressed while strum held: not a new strum
        XCTAssertEqual(strums.count, 2)
        XCTAssertLessThanOrEqual(strums[0], strums[1])
        model.onStrum(nil)
        transport.onReport?(guitarReport())
        transport.onReport?(guitarReport(b4: 0xbf))
        XCTAssertEqual(strums.count, 2)
    }

    // MARK: Input must never wait for the UI

    func testKeysAreSentWithoutWaitingForTheUI() {
        // Measured on hardware: with input handled on the main thread, drawing the menu bar and
        // panel held key presses back 50–100 ms about eight times a second, and chords were missed.
        connectGuitar()
        deferredUI = []
        transport.onReport?(guitarReport(b4: 0xbf, b5: 0xaf))        // green + red + strum down
        XCTAssertEqual(output.events.count, 3, "keys go out even though the UI has not run")
        XCTAssertEqual(model.guitar, .idle, "the drawing catches up later")
        let pending = deferredUI!
        deferredUI = nil
        pending.forEach { $0() }
        XCTAssertEqual(model.guitar.frets, [.green, .red])
        XCTAssertTrue(model.guitar.strumDown)
    }

    func testUIUpdatesAreCoalescedWhileTheUIIsBusy() {
        connectGuitar()
        deferredUI = []
        for b5: UInt8 in [0xef, 0xff, 0xbf, 0xff, 0xf7] { transport.onReport?(guitarReport(b5: b5)) }
        XCTAssertEqual(deferredUI!.count, 1, "one pending refresh, however many reports arrived")
        let pending = deferredUI!
        deferredUI = nil
        pending.forEach { $0() }
        XCTAssertEqual(model.guitar.frets, [.yellow], "and it shows the latest state")
    }

    func testStatusChangesOnlyWithTheConnection() {
        var changes = 0
        let cancellable = model.status.objectWillChange.sink { changes += 1 }
        connectGuitar()
        let afterConnect = changes
        XCTAssertGreaterThan(afterConnect, 0)
        XCTAssertEqual(model.status.connection, .guitar)
        for b5: UInt8 in [0xef, 0xff, 0xbf, 0xff] { transport.onReport?(guitarReport(b5: b5)) }
        XCTAssertEqual(changes, afterConnect, "the menu-bar icon must not be redrawn for every note")
        cancellable.cancel()
    }

    // MARK: A scan left running shows up as a low report rate

    func feedSeconds(_ seconds: Int, reportsPerSecond: Int) {
        for _ in 0..<seconds {
            for _ in 0..<reportsPerSecond { transport.onReport?(guitarReport()) }
            model.tick()
        }
    }

    func testALowReportRateScrubsAnyScanTheAppLeftRunning() {
        model.pair()
        connectGuitar()
        feedSeconds(2, reportsPerSecond: 27)
        XCTAssertEqual(pairing.scrubCalls, 0, "a couple of slow seconds can happen")
        feedSeconds(2, reportsPerSecond: 27)
        XCTAssertEqual(pairing.scrubCalls, 1, "a Wiimote stuck at a third of its rate means a scan is running")
    }

    func testANormalReportRateNeverScrubs() {
        model.pair()
        connectGuitar()
        feedSeconds(10, reportsPerSecond: 90)
        XCTAssertEqual(pairing.scrubCalls, 0)
    }

    func testScrubIsNotRepeatedEverySecond() {
        model.pair()
        connectGuitar()
        feedSeconds(20, reportsPerSecond: 27)
        XCTAssertEqual(pairing.scrubCalls, 1, "give each attempt time to work before trying again")
        feedSeconds(20, reportsPerSecond: 27)
        XCTAssertEqual(pairing.scrubCalls, 2)
    }

    // MARK: Slow-connection warning

    func testASlowGuitarLinkIsFlaggedOnceItLasts() {
        connectGuitar()
        feedSeconds(3, reportsPerSecond: 17)
        XCTAssertFalse(model.linkIsSlow, "a few slow seconds can happen")
        feedSeconds(1, reportsPerSecond: 17)
        XCTAssertTrue(model.linkIsSlow)
    }

    func testANormalLinkIsNeverFlagged() {
        connectGuitar()
        feedSeconds(20, reportsPerSecond: 85)
        XCTAssertFalse(model.linkIsSlow)
    }

    func testTheSlowFlagClearsOnlyOnceTheLinkStaysHealthy() {
        connectGuitar()
        feedSeconds(5, reportsPerSecond: 17)
        feedSeconds(2, reportsPerSecond: 85)
        feedSeconds(1, reportsPerSecond: 17)
        feedSeconds(2, reportsPerSecond: 85)
        XCTAssertTrue(model.linkIsSlow, "the warning must not flicker")
        feedSeconds(1, reportsPerSecond: 85)
        XCTAssertFalse(model.linkIsSlow)
    }

    func testTheSlowFlagClearsWhenTheWiimoteLeaves() {
        connectGuitar()
        feedSeconds(5, reportsPerSecond: 17)
        transport.onDetach?()
        model.tick()
        XCTAssertFalse(model.linkIsSlow)
    }
}
