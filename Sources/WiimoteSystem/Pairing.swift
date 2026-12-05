import Foundation
import IOBluetooth
import WiimoteCore

/// macOS routes a legacy Bluetooth PIN through a string and then packs it into an Int64 with a private
/// CoreBluetooth helper. A Wiimote's PIN is six raw bytes that don't survive the string step, so while
/// pairing we replace the helper's result with the exact bytes. This is undocumented and may stop
/// working in any macOS release; `isAvailable` is how the app finds out.
public enum PinHook {
    private static let className = "CBUtil"
    private static let selector = NSSelectorFromString("preSSPStringToPairingCode:")
    private static let expectedEncoding = "q24@0:8@16"
    private static var installed = false

    /// The value the helper returns once installed.
    public static var code: Int64 = 0

    private static var method: Method? {
        guard let cls = NSClassFromString(className) else { return nil }
        return class_getClassMethod(cls, selector)
    }

    public static var isAvailable: Bool {
        guard let method, let encoding = method_getTypeEncoding(method) else { return false }
        return String(cString: encoding) == expectedEncoding
    }

    public static func install() {
        guard !installed, isAvailable, let method else { return }
        let block: @convention(block) (AnyObject, AnyObject?) -> Int64 = { _, _ in PinHook.code }
        method_setImplementation(method, imp_implementationWithBlock(block))
        installed = true
    }
}

public protocol InquiryControlling: AnyObject {
    func start() -> IOReturn
    func stop() -> IOReturn
}

extension IOBluetoothDeviceInquiry: InquiryControlling {}

/// What the app model needs from the pairing flow.
public protocol PairingControlling: AnyObject {
    var onState: ((Pairing.State) -> Void)? { get set }
    func start()
    func cancel()
    /// Abandons whatever is in progress and returns to `.idle`, stopping any scan.
    func reset()
    /// Abandons whatever is in progress and reports `message` as a failure the person can retry from.
    func fail(_ message: String)
    /// Ends any scan macOS is still re-running for this app. Invisible to the person.
    func scrubScan()
}

/// Finds a Wiimote that is in sync mode (red button), pairs it if needed, and asks macOS to connect it.
/// After that macOS attaches it as a HID device and `HIDTransport` takes over.
///
/// Use from the main thread only. A Bluetooth scan runs only between `start()` and the first
/// state after `.scanning`; nothing else in the app may scan, because an active scan cuts the
/// Wiimote's report rate to about a third.
public final class Pairing: NSObject, PairingControlling, IOBluetoothDeviceInquiryDelegate, IOBluetoothDevicePairDelegate {
    public enum State: Equatable {
        case idle, scanning, pairing, connecting, done
        case failed(String)
    }

    /// macOS ignores a `stop()` sent in the first moments after `start()`. It is supposed to announce
    /// the start through a delegate callback, but macOS 27 never sends it, so a scan also counts as
    /// running once it reports any device or once this long has passed.
    static let scanStartGrace: TimeInterval = 1.5
    static let scanTimeout: TimeInterval = 25
    static let pairTimeout: TimeInterval = 20
    static let connectTimeout: TimeInterval = 20
    static let notFoundMessage = "No Wiimote found. Press the red sync button, then try again."

    public var onState: ((State) -> Void)?
    public private(set) var state: State = .idle { didSet { if state != oldValue { onState?(state) } } }

    private let hookAvailable: Bool
    private let hostAddress: () -> String?
    private let installHook: () -> Void
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void
    private let makeInquiry: (IOBluetoothDeviceInquiryDelegate) -> InquiryControlling

    /// The scan in flight. Kept until its completion callback, even after the state has moved on,
    /// so that a scan which starts late can still be stopped.
    private var inquiry: InquiryControlling?
    private var inquiryHasStarted = false
    private var stopRequested = false
    /// Whether `stop()` has actually been sent to the scan in flight.
    private var stopSent = false
    private var cancelled = false
    private var pin: [UInt8] = []
    private var found: IOBluetoothDevice?
    private var devicePair: IOBluetoothDevicePair?
    /// Bumped whenever the flow starts over, so timeouts and replies from an earlier attempt are ignored.
    private var attempt = 0

    public init(hookAvailable: Bool = PinHook.isAvailable,
                hostAddress: @escaping () -> String? = { IOBluetoothHostController.default()?.addressAsString() },
                installHook: @escaping () -> Void = PinHook.install,
                schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                },
                makeInquiry: @escaping (IOBluetoothDeviceInquiryDelegate) -> InquiryControlling = { delegate in
                    let inquiry = IOBluetoothDeviceInquiry(delegate: delegate)!
                    inquiry.inquiryLength = 10
                    inquiry.updateNewDeviceNames = true
                    return inquiry
                }) {
        self.hookAvailable = hookAvailable
        self.hostAddress = hostAddress
        self.installHook = installHook
        self.schedule = schedule
        self.makeInquiry = makeInquiry
    }

    public static func isWiimote(name: String?, classOfDevice: UInt32) -> Bool {
        // A device that reports a name must report the Wiimote's own ("Nintendo RVL-CNT-01", or
        // "…-TR" on later models). Class of device alone counts only before the name has arrived.
        // Both are spoofable by a nearby device, so this narrows mistakes rather than proving identity:
        // the real safeguards are that a scan happens only when the person presses Pair, and that
        // only Nintendo's HID vendor/product IDs are ever read as a controller afterwards.
        if let name { return name.hasPrefix("Nintendo RVL-CNT-01") }
        return [0x002504, 0x000508, 0x002594].contains(classOfDevice)
    }

    // MARK: PairingControlling

    public func start() {
        switch state {
        case .scanning, .pairing, .connecting: return
        case .idle, .done, .failed: break
        }
        guard hookAvailable else {
            state = .failed("Pairing isn't supported on this version of macOS.")
            return
        }
        guard let pin = hostAddress().flatMap(PinCode.syncPin(hostAddress:)), PinCode.isDeliverable(pin) else {
            state = .failed("This Mac's Bluetooth address can't be used to pair a Wiimote.")
            return
        }
        self.pin = pin
        installHook()

        attempt += 1
        let thisAttempt = attempt
        inquiryHasStarted = false
        stopRequested = false
        stopSent = false
        cancelled = false
        found = nil
        let inquiry = makeInquiry(self)
        self.inquiry = inquiry
        state = .scanning
        if inquiry.start() != kIOReturnSuccess {
            self.inquiry = nil
            state = .failed("Bluetooth isn't available. Turn it on and try again.")
            return
        }
        schedule(Self.scanStartGrace) { [weak self, weak inquiry] in
            guard let self, let inquiry else { return }
            self.inquiryIsRunning(sender: inquiry)
        }
        // If macOS never calls back (Bluetooth off, permission denied), don't spin forever.
        schedule(Self.scanTimeout) { [weak self] in
            guard let self, self.attempt == thisAttempt, self.state == .scanning else { return }
            self.requestStop()
            self.state = .failed(Self.notFoundMessage)
        }
    }

    public func cancel() {
        guard state == .scanning else { return }
        cancelled = true
        requestStop()
    }

    public func reset() {
        abandon()
        state = .idle
    }

    public func fail(_ message: String) {
        abandon()
        state = .failed(message)
    }

    private func abandon() {
        attempt += 1
        if inquiry != nil { requestStop() }
        devicePair?.delegate = nil
        devicePair?.stop()
        devicePair = nil
        found = nil
    }

    /// macOS ignores `stop()` on an inquiry that hasn't started yet and then rescans every ~13 s for
    /// the life of the process, so a stop requested early is held until the scan is known to be running.
    private func requestStop() {
        guard !stopRequested else { return }
        stopRequested = true
        if inquiryHasStarted { sendStop() }
    }

    private func sendStop() {
        guard !stopSent else { return }
        stopSent = true
        _ = inquiry?.stop()
    }

    /// Starts a scan only in order to stop it. A stop sent to a running scan is the one thing that
    /// reliably ends macOS's re-running of scans for this app, whatever left them going.
    public func scrubScan() {
        switch state {
        case .scanning, .pairing, .connecting: return
        case .idle, .done, .failed: break
        }
        guard inquiry == nil else { return }
        let scan = makeInquiry(self)
        inquiry = scan
        inquiryHasStarted = false
        stopSent = false
        stopRequested = true        // stop as soon as it is known to be running
        cancelled = true            // and never act on anything it finds
        found = nil
        guard scan.start() == kIOReturnSuccess else {
            inquiry = nil
            return
        }
        schedule(Self.scanStartGrace) { [weak self, weak scan] in
            guard let self, let scan else { return }
            self.inquiryIsRunning(sender: scan)
        }
    }

    // MARK: Scan events

    private func isCurrent(_ sender: AnyObject?) -> Bool {
        guard let inquiry, let sender else { return false }
        return sender === inquiry
    }

    func inquiryStarted(sender: AnyObject?) {
        inquiryIsRunning(sender: sender)
    }

    /// Called by whichever comes first: the start callback, a discovered device, or the grace period.
    private func inquiryIsRunning(sender: AnyObject?) {
        guard isCurrent(sender), !inquiryHasStarted else { return }
        inquiryHasStarted = true
        if stopRequested { sendStop() }
    }

    func inquiryFound(sender: AnyObject?, device: IOBluetoothDevice?) {
        inquiryIsRunning(sender: sender)
        guard isCurrent(sender), state == .scanning, found == nil, !cancelled, let device,
              Self.isWiimote(name: device.name, classOfDevice: device.classOfDevice) else { return }
        found = device
        requestStop()
    }

    /// macOS reports completion more than once per scan, and a late duplicate can arrive after the
    /// next scan has begun, so only the scan in flight counts.
    func inquiryCompleted(sender: AnyObject?) {
        guard isCurrent(sender) else { return }
        // Always say stop, even to a scan that ran its full length: left alone, macOS re-runs it
        // every ~13 s for as long as the app lives, and the Wiimote drops to a third of its rate.
        sendStop()
        inquiry = nil
        guard state == .scanning else { return }       // already timed out, reset or failed
        if cancelled {
            state = .idle
        } else if let device = found {
            device.isPaired() ? connect(device) : pair(device)
        } else {
            state = .failed(Self.notFoundMessage)
        }
    }

    public func deviceInquiryStarted(_ sender: IOBluetoothDeviceInquiry!) {
        inquiryStarted(sender: sender)
    }

    public func deviceInquiryDeviceFound(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!) {
        inquiryFound(sender: sender, device: device)
    }

    public func deviceInquiryDeviceNameUpdated(_ sender: IOBluetoothDeviceInquiry!, device: IOBluetoothDevice!,
                                               devicesRemaining: UInt32) {
        inquiryFound(sender: sender, device: device)
    }

    public func deviceInquiryComplete(_ sender: IOBluetoothDeviceInquiry!, error: IOReturn, aborted: Bool) {
        inquiryCompleted(sender: sender)
    }

    // MARK: Pairing

    private func pair(_ device: IOBluetoothDevice) {
        state = .pairing
        guard let devicePair = IOBluetoothDevicePair(device: device) else {
            state = .failed("Couldn't pair. Press the sync button and try again.")
            return
        }
        devicePair.delegate = self
        self.devicePair = devicePair
        if devicePair.start() != kIOReturnSuccess {
            finishPairing(success: false)
            return
        }
        let thisAttempt = attempt
        schedule(Self.pairTimeout) { [weak self] in
            guard let self, self.attempt == thisAttempt, self.state == .pairing else { return }
            self.devicePair?.stop()
            self.finishPairing(success: false)
        }
    }

    public func devicePairingPINCodeRequest(_ sender: Any!) {
        PinHook.code = PinCode.packed(pin)
        var code = BluetoothPINCode()
        withUnsafeMutableBytes(of: &code) { $0.copyBytes(from: pin) }
        devicePair?.replyPINCode(pin.count, pinCode: &code)
    }

    public func devicePairingFinished(_ sender: Any!, error: IOReturn) {
        finishPairing(success: error == kIOReturnSuccess)
    }

    private func finishPairing(success: Bool) {
        guard state == .pairing else { return }        // fires more than once per attempt
        devicePair?.delegate = nil
        devicePair = nil
        found = nil
        // After a fresh pairing macOS connects the Wiimote's HID service by itself.
        state = success ? .done : .failed("Couldn't pair. Press the sync button and try again.")
    }

    /// A Wiimote that is already paired just needs macOS to connect to it; its HID service then
    /// attaches on its own. The call blocks waiting for a reply that is delivered on the main queue,
    /// so it must run off the main thread.
    private func connect(_ device: IOBluetoothDevice) {
        state = .connecting
        let thisAttempt = attempt
        let failure = State.failed("Couldn't connect. Press the sync button and try again.")
        DispatchQueue.global(qos: .userInitiated).async {
            let result = device.openConnection()
            DispatchQueue.main.async { [weak self] in
                guard let self, self.attempt == thisAttempt, self.state == .connecting else { return }
                self.found = nil
                self.state = result == kIOReturnSuccess ? .done : failure
            }
        }
        schedule(Self.connectTimeout) { [weak self] in
            guard let self, self.attempt == thisAttempt, self.state == .connecting else { return }
            self.found = nil
            self.state = failure
        }
    }
}
