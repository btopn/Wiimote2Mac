import XCTest
import IOBluetooth
@testable import WiimoteSystem

final class FakeInquiry: InquiryControlling {
    var startResult: IOReturn = kIOReturnSuccess
    var startCalls = 0
    var stopCalls = 0
    func start() -> IOReturn { startCalls += 1; return startResult }
    func stop() -> IOReturn { stopCalls += 1; return kIOReturnSuccess }
}

final class PairingTests: XCTestCase {
    var states: [Pairing.State] = []
    var inquiry = FakeInquiry()
    var inquiriesMade = 0
    var scheduled: [(delay: TimeInterval, work: () -> Void)] = []

    func makePairing(hookAvailable: Bool = true, hostAddress: String? = "a4-83-e7-12-34-56") -> Pairing {
        let pairing = Pairing(hookAvailable: hookAvailable, hostAddress: { hostAddress }, installHook: {},
                              schedule: { [unowned self] delay, work in self.scheduled.append((delay, work)) }) { [unowned self] _ in
            self.inquiriesMade += 1
            return self.inquiry
        }
        pairing.onState = { [unowned self] in self.states.append($0) }
        return pairing
    }

    /// Runs the timer the flow scheduled with this delay (the most recent one, if several).
    func fire(delay: TimeInterval, file: StaticString = #filePath, line: UInt = #line) {
        guard let entry = scheduled.last(where: { $0.delay == delay }) else {
            return XCTFail("nothing scheduled with delay \(delay)", file: file, line: line)
        }
        entry.work()
    }

    func testHookUnavailableBlocksPairing() {
        let pairing = makePairing(hookAvailable: false)
        pairing.start()
        XCTAssertEqual(states, [.failed("Pairing isn't supported on this version of macOS.")])
        XCTAssertEqual(inquiriesMade, 0, "must not scan when pairing can't work")
    }

    func testUnusableHostAddressBlocksPairing() {
        let pairing = makePairing(hostAddress: "a4-83-00-12-34-56")
        pairing.start()
        XCTAssertEqual(states, [.failed("This Mac's Bluetooth address can't be used to pair a Wiimote.")])
        XCTAssertEqual(inquiriesMade, 0)
    }

    func testStartScans() {
        let pairing = makePairing()
        pairing.start()
        XCTAssertEqual(states, [.scanning])
        XCTAssertEqual(inquiry.startCalls, 1)
    }

    func testSecondStartWhileScanningIsIgnored() {
        let pairing = makePairing()
        pairing.start()
        pairing.start()
        XCTAssertEqual(inquiriesMade, 1)
    }

    func testInquiryStartFailureReportsBluetoothProblem() {
        inquiry.startResult = kIOReturnError
        let pairing = makePairing()
        pairing.start()
        XCTAssertEqual(states.last, .failed("Bluetooth isn't available. Turn it on and try again."))
    }

    func testCancelBeforeScanHasStartedWaitsThenStops() {
        // Stopping an inquiry that hasn't really started is ignored by macOS, which then rescans forever.
        let pairing = makePairing()
        pairing.start()
        pairing.cancel()
        XCTAssertEqual(inquiry.stopCalls, 0)
        pairing.inquiryStarted(sender: inquiry)
        XCTAssertEqual(inquiry.stopCalls, 1)
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(states.last, .idle)
    }

    func testSeeingAnyDeviceProvesTheScanIsRunning() {
        // macOS 27 never sends the "inquiry started" callback, so waiting for it meant never stopping:
        // the scan ran on for up to 80 s after the Wiimote was found, past its 20 s sync window.
        let pairing = makePairing()
        pairing.start()
        pairing.cancel()
        XCTAssertEqual(inquiry.stopCalls, 0)
        pairing.inquiryFound(sender: inquiry, device: nil)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testScanCountsAsRunningAfterAShortGracePeriod() {
        let pairing = makePairing()
        pairing.start()
        pairing.cancel()
        XCTAssertEqual(inquiry.stopCalls, 0)
        fire(delay: 1.5)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testGracePeriodFromAnEarlierScanDoesNotMarkTheNextOneRunning() {
        let pairing = makePairing()
        let first = inquiry
        pairing.start()
        let firstGrace = scheduled.last { $0.delay == 1.5 }!
        pairing.inquiryCompleted(sender: first)
        inquiry = FakeInquiry()
        pairing.start()
        pairing.cancel()
        firstGrace.work()
        XCTAssertEqual(inquiry.stopCalls, 0, "the new scan has not had its own grace period yet")
    }

    func testCancelAfterScanStartedStopsImmediately() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.cancel()
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testScanEndingWithoutAWiimoteFails() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(states.last, .failed("No Wiimote found. Press the red sync button, then try again."))
    }

    func testDuplicateCompleteCallbackIsIgnored() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.inquiryCompleted(sender: inquiry)
        let count = states.count
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(states.count, count)
    }

    func testScanWatchdogFailsThenStopsAnInquiryThatStartsLate() {
        let pairing = makePairing()
        pairing.start()
        fire(delay: 25)
        XCTAssertEqual(states.last, .failed("No Wiimote found. Press the red sync button, then try again."))
        XCTAssertEqual(inquiry.stopCalls, 0, "it hasn't started, so stop would be ignored")
        pairing.inquiryStarted(sender: inquiry)
        XCTAssertEqual(inquiry.stopCalls, 1, "a scan must never be left running")
    }

    func testWatchdogFromAnEarlierAttemptDoesNothing() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.inquiryCompleted(sender: inquiry)      // fails: no Wiimote
        let firstWatchdog = scheduled.last { $0.delay == 25 }!
        pairing.start()
        firstWatchdog.work()
        XCTAssertEqual(states.last, .scanning)
    }

    func testCompleteFromAnEarlierScanIsIgnored() {
        let pairing = makePairing()
        let first = inquiry
        pairing.start()
        pairing.inquiryStarted(sender: first)
        pairing.inquiryCompleted(sender: first)
        inquiry = FakeInquiry()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.inquiryCompleted(sender: first)         // the duplicate callback macOS sends per scan
        XCTAssertEqual(states.last, .scanning, "a stale callback must not end the new scan")
        pairing.cancel()
        XCTAssertEqual(inquiry.stopCalls, 1, "and the new scan must still be stoppable")
    }

    func testResetWhileScanningGoesIdleAndStopsTheScan() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.reset()
        XCTAssertEqual(states.last, .idle)
        XCTAssertEqual(inquiry.stopCalls, 1)
        pairing.start()
        XCTAssertEqual(states.last, .scanning, "reset leaves it ready to pair again")
    }

    func testResetBeforeScanStartedStillStopsItOnceStarted() {
        let pairing = makePairing()
        pairing.start()
        pairing.reset()
        XCTAssertEqual(inquiry.stopCalls, 0)
        pairing.inquiryStarted(sender: inquiry)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testFailReportsMessageAndAllowsRetry() {
        let pairing = makePairing()
        pairing.fail("Paired, but the Wiimote didn't connect. Press the sync button and try again.")
        XCTAssertEqual(states.last, .failed("Paired, but the Wiimote didn't connect. Press the sync button and try again."))
        pairing.start()
        XCTAssertEqual(states.last, .scanning)
    }

    // MARK: A scan must never outlive the pairing flow

    func testAScanThatEndsByItselfIsStillExplicitlyStopped() {
        // Seen on hardware: a scan that ran its full length was never told to stop, and macOS then
        // re-ran it every 13 s for 13 minutes, cutting the Wiimote's report rate to under a third.
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testAScanAlreadyStoppedIsNotStoppedTwice() {
        let pairing = makePairing()
        pairing.start()
        pairing.inquiryStarted(sender: inquiry)
        pairing.cancel()
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testScrubStartsAThrowawayScanAndStopsItOnceRunning() {
        // The only reliable way to end a scan macOS is re-running for this app: start one and stop it.
        let pairing = makePairing()
        pairing.scrubScan()
        XCTAssertEqual(inquiriesMade, 1)
        XCTAssertEqual(inquiry.startCalls, 1)
        XCTAssertEqual(inquiry.stopCalls, 0)
        XCTAssertEqual(states, [], "scrubbing is invisible to the person")
        fire(delay: 1.5)
        XCTAssertEqual(inquiry.stopCalls, 1)
    }

    func testScrubDoesNothingWhileARealScanIsRunning() {
        let pairing = makePairing()
        pairing.start()
        pairing.scrubScan()
        XCTAssertEqual(inquiriesMade, 1)
    }

    func testScrubDoesNotPairWithAnythingItFinds() {
        let pairing = makePairing()
        pairing.scrubScan()
        pairing.inquiryFound(sender: inquiry, device: nil)
        pairing.inquiryCompleted(sender: inquiry)
        XCTAssertEqual(states, [])
    }

    func testRecognisesWiimotes() {
        XCTAssertTrue(Pairing.isWiimote(name: "Nintendo RVL-CNT-01", classOfDevice: 0))
        XCTAssertTrue(Pairing.isWiimote(name: "Nintendo RVL-CNT-01-TR", classOfDevice: 0))
        XCTAssertTrue(Pairing.isWiimote(name: nil, classOfDevice: 0x002594))
        XCTAssertTrue(Pairing.isWiimote(name: nil, classOfDevice: 0x002504))
        XCTAssertTrue(Pairing.isWiimote(name: nil, classOfDevice: 0x000508))
        XCTAssertFalse(Pairing.isWiimote(name: "Some Television", classOfDevice: 0x042438))
        XCTAssertFalse(Pairing.isWiimote(name: nil, classOfDevice: 0))
        XCTAssertFalse(Pairing.isWiimote(name: "Keyboard (Nintendo RVL-CNT-01)", classOfDevice: 0x002540),
                       "the name must start with the Wiimote's model name, not merely contain it")
        XCTAssertFalse(Pairing.isWiimote(name: "Nintendo RVL-WBC-01", classOfDevice: 0), "balance board, not a Wiimote")
        XCTAssertFalse(Pairing.isWiimote(name: "Totally A Keyboard", classOfDevice: 0x002594),
                       "a device that names itself as something else is not paired on class alone")
    }
}
