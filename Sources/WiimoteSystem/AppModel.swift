import Combine
import Foundation
import WiimoteCore

/// What the menu-bar icon shows. Kept apart from `AppModel` so the icon is redrawn only when the
/// connection changes, not on every note.
public final class StatusModel: ObservableObject {
    @Published public fileprivate(set) var connection: AppModel.Connection = .noWiimote
}

/// Connects the Wiimote transport to the handshake, the guitar parser, the key mapper and the key
/// output, and publishes what the panel shows.
///
/// There are two sides, and they must stay apart:
///
/// - The **input side** turns reports into key presses. It runs wherever the transport delivers
///   reports (in the app, a dedicated high-priority queue) and never waits for the UI. Measured on
///   hardware: when this ran on the main thread, drawing the menu bar and panel held key presses
///   back 50–100 ms about eight times a second, and chords were missed in Clone Hero.
/// - The **UI side** is the `@Published` state, touched only on the main thread. It is handed the
///   latest snapshot whenever the main thread gets round to it; snapshots in between are skipped.
///
/// `input` and `ui` say how to get onto each side. Both default to "run right here", which is what
/// the tests use.
public final class AppModel: ObservableObject {
    public enum Connection: Equatable {
        case noWiimote, wiimote, guitar, unsupportedAccessory
    }

    // MARK: UI side (main thread)

    @Published public private(set) var connection: Connection = .noWiimote
    @Published public private(set) var buttons: CoreButtons = []
    @Published public private(set) var guitar: GuitarState = .idle
    @Published public private(set) var tilt = false
    @Published public private(set) var batteryPercent: Int?
    @Published public private(set) var pairing: Pairing.State = .idle
    @Published public private(set) var accessibilityGranted: Bool
    @Published public private(set) var reportsPerSecond = 0
    /// The guitar has been reporting too rarely for several seconds, so strums and frets are late.
    @Published public private(set) var linkIsSlow = false

    public let status = StatusModel()

    /// While the panel is open no keys are sent: the person is looking at the drawing, and the app
    /// behind the panel would otherwise be typed into. The drawing keeps updating.
    public var panelIsOpen = false {
        didSet { if panelIsOpen != oldValue { updatePause() } }
    }

    /// Keys are paused during calibration too: the person strums along to clicks, and those strums
    /// must not land in whatever app is behind the calibration window.
    public var calibrationIsOpen = false {
        didSet { if calibrationIsOpen != oldValue { updatePause() } }
    }

    private func updatePause() {
        let pause = panelIsOpen || calibrationIsOpen
        input { [weak self] in self?.setPaused(pause) }
    }

    /// Called on the input side, the moment a strum arrives, with its arrival time on `HostClock`.
    /// Only a press counts, not the release. Pass nil to stop.
    public func onStrum(_ handler: ((Double) -> Void)?) {
        input { [weak self] in self?.strumHandler = handler }
    }

    private let accessibilityCheck: () -> Bool
    private let makePairing: () -> PairingControlling
    private var pairingFlow: PairingControlling?
    private var secondsPairedWithoutAttach = 0
    private var slowSeconds = 0
    private var healthySeconds = 0
    private var secondsSinceScrub = AppModel.scrubCooldown
    private var timer: Timer?

    private let input: (@escaping () -> Void) -> Void
    private let ui: (@escaping () -> Void) -> Void

    // MARK: Input side (wherever the transport delivers reports)

    private struct Shown: Equatable {
        var connection: Connection = .noWiimote
        var buttons: CoreButtons = []
        var guitar: GuitarState = .idle
        var tilt = false
        var batteryPercent: Int?
        var reportsPerSecond = 0
    }

    private let transport: WiimoteTransport
    private let output: KeyOutput
    private let trace: TraceRecorder?

    private var attached = false
    private var paused = false
    private var strumHandler: ((Double) -> Void)?
    private var sequencer = ConnectionSequencer()
    private var tiltDetector = TiltDetector()
    private var mapper = KeyMapper()
    private var secondsHandshakeStalled = 0
    private var reportCount = 0
    private var lastAccelNote: TimeInterval = 0
    private var shown = Shown()

    // MARK: Hand-off between the two sides

    private let handoffLock = NSLock()
    private var pendingShown: Shown?
    private var refreshScheduled = false

    static let pairedButNotAttachedLimit = 15
    /// A healthy Wiimote sends about 90 reports a second; with a Bluetooth scan running it sends about 27.
    public static let slowReportRate = 50
    static let slowSecondsBeforeScrub = 4
    static let scrubCooldown = 20
    static let healthySecondsBeforeAllClear = 3

    public init(transport: WiimoteTransport,
                output: KeyOutput,
                accessibilityCheck: @escaping () -> Bool = { Accessibility.isGranted },
                makePairing: @escaping () -> PairingControlling = { Pairing() },
                trace: TraceRecorder? = nil,
                input: @escaping (@escaping () -> Void) -> Void = { $0() },
                ui: @escaping (@escaping () -> Void) -> Void = { $0() }) {
        self.transport = transport
        self.output = output
        self.accessibilityCheck = accessibilityCheck
        self.makePairing = makePairing
        self.trace = trace
        self.input = input
        self.ui = ui
        accessibilityGranted = accessibilityCheck()

        transport.onAttach = { [weak self] in self?.didAttach() }
        transport.onDetach = { [weak self] in self?.didDetach() }
        transport.onReport = { [weak self] in self?.didReceive($0) }
        transport.start()
    }

    deinit { timer?.invalidate() }

    /// Starts the once-a-second housekeeping. The app calls this; tests call `tick()` themselves.
    public func startHousekeeping() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    public static func batteryPercent(raw: UInt8) -> Int { min(100, Int(raw) * 100 / 200) }

    // MARK: Actions (main thread)

    public func pair() {
        let flow = pairingFlow ?? makePairing()
        pairingFlow = flow
        flow.onState = { [weak self] in self?.setPublished(\.pairing, $0) }
        flow.start()
    }

    public func cancelPairing() { pairingFlow?.cancel() }

    public func refreshAccessibility() { setPublished(\.accessibilityGranted, accessibilityCheck()) }

    public func requestAccessibility() { Accessibility.prompt() }

    /// Disconnects the Wiimote so it switches off and stops using its batteries. Held keys are
    /// released at once; the panel goes back to Pair when macOS reports the Wiimote gone.
    public func disconnect() {
        input { [weak self] in
            guard let self, self.attached else { return }
            self.trace?.note("DISCONNECT requested")
            self.apply(nil)
            self.publish()
            self.transport.disconnect()
        }
    }

    /// Once-a-second housekeeping. Everything here is a safety net for something that normally
    /// resolves by itself through a callback.
    public func tick() {
        input { [weak self] in self?.inputTick() }
        refreshAccessibility()

        // A Wiimote stuck well below its normal rate means a Bluetooth scan is running. If this app
        // left one going, end it; nothing else slows play this badly without any visible sign.
        secondsSinceScrub += 1
        if connection != .noWiimote, reportsPerSecond > 0, reportsPerSecond < Self.slowReportRate {
            slowSeconds += 1
            if slowSeconds >= Self.slowSecondsBeforeScrub, secondsSinceScrub >= Self.scrubCooldown {
                secondsSinceScrub = 0
                pairingFlow?.scrubScan()
            }
        } else {
            slowSeconds = 0
        }
        updateLinkIsSlow()

        // Pairing said it worked, but macOS never attached the Wiimote.
        if pairing == .done, connection == .noWiimote {
            secondsPairedWithoutAttach += 1
            if secondsPairedWithoutAttach >= Self.pairedButNotAttachedLimit {
                secondsPairedWithoutAttach = 0
                pairingFlow?.fail("Paired, but the Wiimote didn't connect. Press the sync button and try again.")
            }
        } else {
            secondsPairedWithoutAttach = 0
        }
    }

    /// Slow to raise and slow to clear, so a link that comes and goes doesn't make the warning flicker.
    private func updateLinkIsSlow() {
        healthySeconds = reportsPerSecond >= Self.slowReportRate ? healthySeconds + 1 : 0
        if connection != .guitar || healthySeconds >= Self.healthySecondsBeforeAllClear {
            setPublished(\.linkIsSlow, false)
        } else if slowSeconds >= Self.slowSecondsBeforeScrub {
            setPublished(\.linkIsSlow, true)
        }
    }

    // MARK: Input side

    private func inputTick() {
        shown.reportsPerSecond = reportCount
        let silent = reportCount == 0
        reportCount = 0

        if attached {
            // A lost reply during the handshake would otherwise leave the panel dead until a replug.
            if sequencer.phase == .streaming {
                secondsHandshakeStalled = 0
            } else {
                secondsHandshakeStalled += 1
                if secondsHandshakeStalled >= 2 {
                    secondsHandshakeStalled = 0
                    sequencer.start().forEach(transport.send)
                }
            }
            // macOS takes seconds to notice a dead Bluetooth link. A streaming Wiimote that has
            // been silent for a whole second is gone as far as held keys are concerned.
            if silent { apply(nil) }
        }
        publish()
    }

    private func setPaused(_ paused: Bool) {
        guard paused != self.paused else { return }
        self.paused = paused
        trace?.note("PAUSE \(paused ? "on" : "off")")
        if paused { mapper.update(nil).forEach(output.post) }
    }

    private func didAttach() {
        trace?.note("ATTACH")
        attached = true
        secondsHandshakeStalled = 0
        sequencer = ConnectionSequencer()
        sequencer.start().forEach(transport.send)
        // Pairing's job is over. This also stops a scan that is still running, which would
        // otherwise cut the report rate to a third while the person plays.
        ui { [weak self] in self?.pairingFlow?.reset() }
        refresh()
    }

    private func didDetach() {
        trace?.note("DETACH")
        attached = false
        sequencer = ConnectionSequencer()
        shown.buttons = []
        ui { [weak self] in self?.pairingFlow?.reset() }    // so the panel offers Pair again
        refresh()
    }

    private func didReceive(_ bytes: [UInt8]) {
        let arrived = strumHandler == nil ? 0 : HostClock.now()
        guard attached, let report = InputReport.parse(bytes) else { return }
        trace?.reportArrived()
        reportCount += 1
        sequencer.handle(report).forEach(transport.send)

        refreshConnection()
        defer { publish() }
        guard case let .data(buttons, accel, ext) = report else {
            // Status, ack and read reports say nothing about the controls. While a guitar is
            // attached, leave held keys alone; otherwise make sure nothing stays held.
            if sequencer.ext != .guitar { apply(nil) }
            return
        }
        shown.buttons = buttons
        guard sequencer.ext == .guitar, let state = GuitarState(ext: ext) else {
            apply(nil)
            return
        }
        if let strumHandler, state.strumUp || state.strumDown, !(shown.guitar.strumUp || shown.guitar.strumDown) {
            strumHandler(arrived)
        }
        let tilted = accel.map { tiltDetector.update($0) } ?? shown.tilt
        if let trace, let accel {
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastAccelNote >= 0.25 {
                lastAccelNote = now
                trace.note("ACCEL x=\(accel.x) y=\(accel.y) z=\(accel.z) tilt=\(tilted ? 1 : 0)")
            }
        }
        apply(ControllerSnapshot(guitar: state, tilt: tilted))
    }

    private func refresh() {
        refreshConnection()
        apply(nil)
        publish()
    }

    private func refreshConnection() {
        shown.batteryPercent = attached ? sequencer.battery.map(Self.batteryPercent(raw:)) : nil
        if !attached {
            shown.connection = .noWiimote
        } else {
            switch sequencer.ext {
            case .none: shown.connection = .wiimote
            case .guitar: shown.connection = .guitar
            case .unsupported: shown.connection = .unsupportedAccessory
            }
        }
    }

    /// Records the guitar state for the drawing and sends whatever key changes follow from it.
    /// nil means "no guitar right now": everything held is released.
    private func apply(_ snapshot: ControllerSnapshot?) {
        if snapshot == nil { tiltDetector = TiltDetector() }
        let guitar = snapshot?.guitar ?? .idle
        let tilt = snapshot?.tilt ?? false
        if let trace, snapshot != nil, guitar != shown.guitar || tilt != shown.tilt {
            trace.note("STATE frets=\(guitar.frets.rawValue) up=\(guitar.strumUp ? 1 : 0) down=\(guitar.strumDown ? 1 : 0) whammy=\(guitar.whammy) tilt=\(tilt ? 1 : 0) paused=\(paused ? 1 : 0)")
        }
        shown.guitar = guitar
        shown.tilt = tilt
        mapper.update(paused ? nil : snapshot).forEach(output.post)
    }

    // MARK: Hand-off

    /// Offers the latest state to the UI side. If a refresh is already waiting for the main
    /// thread, it will simply pick up this newer state instead of the one it was scheduled for.
    private func publish() {
        handoffLock.lock()
        let changed = pendingShown != shown
        pendingShown = shown
        let schedule = changed && !refreshScheduled
        if schedule { refreshScheduled = true }
        handoffLock.unlock()
        guard schedule else { return }
        ui { [weak self] in self?.showLatest() }
    }

    private func showLatest() {
        handoffLock.lock()
        let latest = pendingShown
        refreshScheduled = false
        handoffLock.unlock()
        guard let latest else { return }
        setPublished(\.connection, latest.connection)
        setPublished(\.buttons, latest.buttons)
        setPublished(\.guitar, latest.guitar)
        setPublished(\.tilt, latest.tilt)
        setPublished(\.batteryPercent, latest.batteryPercent)
        setPublished(\.reportsPerSecond, latest.reportsPerSecond)
        if status.connection != latest.connection { status.connection = latest.connection }
    }

    /// Only touch a published property when its value actually changes.
    private func setPublished<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
