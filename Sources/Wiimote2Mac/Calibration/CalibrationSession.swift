import AVFoundation
import AppKit
import WiimoteCore
import WiimoteSystem

/// Runs the two calibration tests and works out Clone Hero's offsets from them.
///
/// 1. **Listen**: clicks play on a steady beat and the person strums on each one. How late the
///    strums land is the sound's delay plus the guitar's.
/// 2. **Watch**: silent notes scroll down to a line and the person strums as each one crosses.
///    How late those land is the screen's delay plus the guitar's.
///
/// Both are timed on the same clock as the guitar's input, at the moment each strum reaches this
/// app, which is the same moment its key press is sent to Clone Hero.
@MainActor
final class CalibrationSession: ObservableObject {
    enum Phase: Equatable {
        case intro, listening, readyToWatch, watching, results
    }

    @Published private(set) var phase: Phase = .intro
    @Published private(set) var strumCount = 0
    @Published private(set) var problem: String?
    @Published private(set) var audio: CalibrationMeasurement?
    @Published private(set) var video: CalibrationMeasurement?
    /// Editable after the tests; changing one after applying means it needs applying again.
    @Published var audioOffset = 0 { didSet { applied = false } }
    @Published var videoOffset = 0 { didSet { applied = false } }
    @Published private(set) var current: (audio: Int, video: Int)?
    @Published private(set) var cloneHeroRunning = CloneHeroConfig.isRunning
    @Published private(set) var applied = false
    @Published private(set) var quittingCloneHero = false
    @Published private(set) var applyError: String?

    static let bpm = 100.0
    static let countIn = 4
    static let measuredBeats = 16
    static var interval: Double { 60 / bpm }

    /// For previews: draw the watch test frozen at this many seconds in.
    private(set) var previewNoteTime: Double?

    /// When the watch test started, on both clocks: the drawing works in `Date`, strums in `HostClock`.
    private(set) var watchStart: (date: Date, host: Double) = (Date(), 0)

    private let model: AppModel
    private var beats: [Double] = []
    private var strums: [Double] = []
    private var engine: AVAudioEngine?
    private var finish: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []

    init(model: AppModel) {
        self.model = model
        current = CloneHeroConfig.currentOffsets()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.cloneHeroRunning = CloneHeroConfig.isRunning }
            })
        }
    }

    /// For rendering previews of each screen without hardware.
    init(model: AppModel, previewPhase: Phase, audio: CalibrationMeasurement? = nil, video: CalibrationMeasurement? = nil) {
        self.model = model
        phase = previewPhase
        previewNoteTime = 2.33         // a green note just about to land in the slot
        cloneHeroRunning = false
        self.audio = audio
        self.video = video
        current = (170, 0)
        if let audio, let video {
            (audioOffset, videoOffset) = Calibration.cloneHeroOffsets(audioLagMs: audio.lagMs, videoLagMs: video.lagMs)
        }
    }

    deinit {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    }

    // MARK: Lifecycle

    func open() {
        model.calibrationIsOpen = true
        model.onStrum { time in
            DispatchQueue.main.async { [weak self] in self?.strumArrived(at: time) }
        }
    }

    func close() {
        stopRun()
        model.onStrum(nil)
        model.calibrationIsOpen = false
    }

    func restart() {
        stopRun()
        audio = nil
        video = nil
        problem = nil
        applied = false
        applyError = nil
        current = CloneHeroConfig.currentOffsets()
        phase = .intro
    }

    // MARK: The two tests

    func startListening() {
        problem = nil
        do {
            let start = try playClicks()
            beginRun(start: start, phase: .listening)
        } catch {
            problem = "Couldn't play sound: \(error.localizedDescription)"
        }
    }

    func startWatching() {
        problem = nil
        let start = HostClock.now() + 1.5         // a moment for the first notes to scroll in
        watchStart = (Date().addingTimeInterval(start - HostClock.now()), start)
        beginRun(start: start, phase: .watching)
    }

    /// Note times for the drawing, in seconds after `watchStart`. The first `countIn` are warm-up.
    var watchNoteTimes: [Double] {
        (0..<(Self.countIn + Self.measuredBeats)).map { Double($0) * Self.interval }
    }

    private func beginRun(start: Double, phase: Phase) {
        strums = []
        strumCount = 0
        beats = (Self.countIn..<(Self.countIn + Self.measuredBeats)).map { start + Double($0) * Self.interval }
        self.phase = phase
        let end = beats.last! + Self.interval
        let work = DispatchWorkItem { [weak self] in self?.endRun() }
        finish = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (end - HostClock.now()), execute: work)
    }

    private func strumArrived(at time: Double) {
        guard phase == .listening || phase == .watching else { return }
        strums.append(time)
        strumCount += 1
    }

    private func endRun() {
        let running = phase
        stopRun()
        let measurement = Calibration.measure(beats: beats, strums: strums)
        guard let measurement else {
            problem = strums.isEmpty
                ? "No strums came through. Check the guitar is connected, then try again."
                : "Only caught \(strums.count) strums. Strum once on every \(running == .listening ? "click" : "note") and try again."
            phase = running == .listening ? .intro : .readyToWatch
            return
        }
        if running == .listening {
            audio = measurement
            phase = .readyToWatch
        } else {
            video = measurement
            if let audio {
                (audioOffset, videoOffset) = Calibration.cloneHeroOffsets(audioLagMs: audio.lagMs, videoLagMs: measurement.lagMs)
            }
            current = CloneHeroConfig.currentOffsets()
            phase = .results
        }
    }

    private func stopRun() {
        finish?.cancel()
        finish = nil
        engine?.stop()
        engine = nil
        if phase == .listening { phase = .intro }
        if phase == .watching { phase = .readyToWatch }
    }

    // MARK: Sound

    /// Renders every click of the run into one buffer and starts it at a known host time, so each
    /// click's time is exact rather than depending on when a timer happens to fire.
    /// Returns when the first click plays, on `HostClock`.
    private func playClicks() throws -> Double {
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
            throw CocoaError(.featureUnsupported)
        }
        let total = Self.countIn + Self.measuredBeats
        let frames = AVAudioFrameCount((Double(total) * Self.interval + 0.5) * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw CocoaError(.featureUnsupported)
        }
        buffer.frameLength = frames
        let samples = buffer.floatChannelData![0]
        samples.initialize(repeating: 0, count: Int(frames))
        let clickFrames = Int(0.04 * rate)
        for beat in 0..<total {
            let first = Int(Double(beat) * Self.interval * rate)
            // Count-in clicks are lower, so it's clear when the ones that count begin.
            let pitch = beat < Self.countIn ? 1100.0 : 1760.0
            for n in 0..<clickFrames where first + n < Int(frames) {
                let t = Double(n) / rate
                samples[first + n] = Float(sin(2 * .pi * pitch * t) * exp(-t / 0.008) * 0.8)
            }
        }

        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        player.scheduleBuffer(buffer, at: nil)
        let start = HostClock.now() + 0.4
        player.play(at: AVAudioTime(hostTime: HostClock.hostTime(fromSeconds: start)))
        self.engine = engine
        return start
    }

    // MARK: Results

    /// Writes the offsets. Clone Hero rewrites its settings file when it quits, so if it's open it is
    /// asked to quit first and the file is written once it has gone.
    func apply() {
        applyError = nil
        guard CloneHeroConfig.isRunning else { return write() }
        quittingCloneHero = true
        NSRunningApplication.runningApplications(withBundleIdentifier: CloneHeroConfig.bundleID).forEach { $0.terminate() }
        waitForCloneHeroToQuit(deadline: Date().addingTimeInterval(10))
    }

    func openCloneHero() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: CloneHeroConfig.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func waitForCloneHeroToQuit(deadline: Date) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            if !CloneHeroConfig.isRunning {
                // A moment more, in case its last settings write is still landing.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.quittingCloneHero = false
                    self?.write()
                }
            } else if Date() < deadline {
                self.waitForCloneHeroToQuit(deadline: deadline)
            } else {
                self.quittingCloneHero = false
                self.applyError = "Clone Hero didn't quit. Quit it yourself, then click Apply again."
            }
        }
    }

    private func write() {
        do {
            try CloneHeroConfig.apply(audio: audioOffset, video: videoOffset)
            current = CloneHeroConfig.currentOffsets()
            applied = true
        } catch {
            applyError = error.localizedDescription
        }
    }
}
