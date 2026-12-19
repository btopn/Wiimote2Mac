import AppKit
import Combine
import WiimoteCore
import WiimoteSystem

/// Works out Clone Hero's offsets for the speaker or headphones in use.
///
/// 1. **Sound**: notes scroll to a line with a click on each. The click is played early by the delay
///    the sound device reports, and the person nudges it if the two don't line up. That is the
///    audio offset.
/// 2. **Play**: the same notes and clicks, and the person strums along. How late the strums land is
///    the video offset, which moves Clone Hero's hit window to where this person's strums arrive.
///
/// Strumming to clicks alone and to silent notes alone, then subtracting, doesn't work: people strum
/// tens of milliseconds ahead of the beat, by different amounts for sound and for sight, and the
/// difference ends up in the audio offset. Here strums only ever set the hit window, and they are
/// made to sound and notes together, as in the game.
///
/// Strums are timed on the same clock as the clicks, at the moment each one reaches this app, which
/// is the same moment its key press is sent to Clone Hero.
@MainActor
final class CalibrationSession: ObservableObject {
    enum Phase: Equatable {
        case intro, liningUp, readyToPlay, playing, results
    }

    @Published private(set) var phase: Phase = .intro
    @Published private(set) var strumCount = 0
    @Published private(set) var problem: String?
    /// The output being calibrated.
    @Published private(set) var output: AudioOutput?
    /// How much earlier than its note each click is played, in milliseconds.
    @Published private(set) var soundDelay = 0
    @Published private(set) var soundDelaySource = ""
    @Published private(set) var measurement: CalibrationMeasurement?
    /// Editable after the test; changing one after applying means it needs applying again.
    @Published var audioOffset = 0 { didSet { applied = false } }
    @Published var videoOffset = 0 { didSet { applied = false } }
    @Published private(set) var current: Offsets?
    @Published private(set) var cloneHeroRunning = false
    @Published private(set) var applied = false
    @Published private(set) var quittingCloneHero = false
    @Published private(set) var applyError: String?

    static let interval = 0.6           // 100 beats a minute
    static let countIn = 4
    static let measuredBeats = 24
    /// Time for the first notes to scroll in. Also the longest sound delay there is room for.
    private static let leadIn = 1.5

    /// For previews: draw the notes frozen at this many seconds in.
    private(set) var previewNoteTime: Double?

    /// When the first note reaches the line, on both clocks: the drawing works in `Date`, strums and
    /// sound in `HostClock`.
    private(set) var start: (date: Date, host: Double) = (Date(), 0)

    private let model: AppModel
    private var strums: [Double] = []
    /// The Wiimote's report rate, second by second, while playing.
    private var reportRates: [Int] = []
    private var player: ClickPlayer?
    private var finish: DispatchWorkItem?
    private var subscriptions: Set<AnyCancellable> = []

    init(model: AppModel) {
        self.model = model
        output = OffsetKeeper.shared.output
        current = CloneHeroConfig.currentOffsets()
        OffsetKeeper.shared.$cloneHeroRunning.sink { [weak self] in self?.cloneHeroRunning = $0 }.store(in: &subscriptions)
        model.$reportsPerSecond.sink { [weak self] in
            guard let self, self.phase == .playing else { return }
            self.reportRates.append($0)
        }.store(in: &subscriptions)
        OffsetKeeper.shared.$output.dropFirst().sink { [weak self] in self?.outputChanged(to: $0) }.store(in: &subscriptions)
    }

    /// For rendering previews of each screen without hardware.
    init(model: AppModel, previewPhase: Phase) {
        self.model = model
        phase = previewPhase
        previewNoteTime = 2.33         // a note just about to land in the slot
        output = AudioOutput(uid: "preview", name: "MacBook Pro Speakers", latencyMs: 16)
        soundDelay = 16
        soundDelaySource = "what your Mac reports"
        current = Offsets(audio: 170, video: 0)
        strumCount = 3
        measurement = CalibrationMeasurement(lagMs: 11.7, spreadMs: 16.8, hits: 23, beats: 24)
        audioOffset = 16
        videoOffset = 12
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
        measurement = nil
        problem = nil
        applied = false
        applyError = nil
        output = OffsetKeeper.shared.output
        current = CloneHeroConfig.currentOffsets()
        phase = .intro
    }

    private func outputChanged(to new: AudioOutput?) {
        guard new?.uid != output?.uid else { return }
        // Finished results still belong to the output they were measured on.
        guard phase != .results else { return }
        let midway = phase != .intro
        stopRun()
        output = new
        phase = .intro
        problem = midway ? "Sound switched to \(new?.name ?? "another output"), so this needs starting again." : nil
    }

    // MARK: Step 1, sound

    func startLiningUp() {
        guard let output else { problem = "No sound output found."; return }
        if let saved = OffsetKeeper.shared.saved(for: output) {
            soundDelay = saved.audio
            soundDelaySource = "last time"
        } else {
            soundDelay = Int(output.latencyMs.rounded())
            soundDelaySource = "what your Mac reports"
        }
        begin(.liningUp, pattern: ClickPattern(interval: Self.interval, countIn: 0, beats: nil))
    }

    func nudgeSound(_ ms: Int) {
        soundDelay = min(max(soundDelay + ms, -500), 1000)
        player?.setAdvance(Double(soundDelay) / 1000)
    }

    func finishLiningUp() {
        stopRun()
        phase = .readyToPlay
    }

    // MARK: Step 2, play

    func startPlaying() {
        let total = Self.countIn + Self.measuredBeats
        guard begin(.playing, pattern: ClickPattern(interval: Self.interval, countIn: Self.countIn, beats: total)) else { return }
        strums = []
        reportRates = [model.reportsPerSecond]
        strumCount = 0
        let end = start.host + Double(total) * Self.interval
        let work = DispatchWorkItem { [weak self] in self?.endPlaying() }
        finish = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (end - HostClock.now()), execute: work)
    }

    private func strumArrived(at time: Double) {
        guard phase == .playing else { return }
        strums.append(time)
        strumCount += 1
    }

    private func endPlaying() {
        stopRun()
        // Checked first: a slow link also makes strums go missing, and this says why.
        guard Calibration.linkWasHealthy(reportsPerSecond: reportRates, minimum: AppModel.slowReportRate) else {
            problem = "The guitar's Bluetooth connection is running slow, so strums are arriving late and can't be timed. Put your Mac on 5 GHz Wi-Fi or turn Wi-Fi off, then retry."
            phase = .readyToPlay
            return
        }
        let beats = (Self.countIn..<(Self.countIn + Self.measuredBeats)).map { start.host + Double($0) * Self.interval }
        guard let result = Calibration.measure(beats: beats, strums: strums) else {
            problem = strums.isEmpty
                ? "No strums came through. Check the guitar is connected, then try again."
                : "Too few strums landed near a note. Strum once on every note and try again."
            phase = .readyToPlay
            return
        }
        measurement = result
        audioOffset = soundDelay
        videoOffset = Int(result.lagMs.rounded())
        current = CloneHeroConfig.currentOffsets()
        phase = .results
    }

    // MARK: Notes and clicks

    @discardableResult
    private func begin(_ phase: Phase, pattern: ClickPattern) -> Bool {
        stopRun()
        problem = nil
        let host = HostClock.now() + Self.leadIn
        do {
            player = try ClickPlayer(pattern: pattern, start: host, advance: Double(soundDelay) / 1000)
        } catch {
            problem = "Couldn't play sound: \(error.localizedDescription)"
            return false
        }
        start = (Date().addingTimeInterval(host - HostClock.now()), host)
        self.phase = phase
        return true
    }

    private func stopRun() {
        finish?.cancel()
        finish = nil
        player?.stop()
        player = nil
    }

    // MARK: Results

    /// Writes the offsets and remembers them for this output. Clone Hero rewrites its settings file
    /// when it quits, so if it's open it is asked to quit first.
    func apply() {
        applyError = nil
        quittingCloneHero = CloneHeroConfig.isRunning
        Task {
            let closed = await CloneHeroConfig.quit()
            quittingCloneHero = false
            guard closed else {
                applyError = "Clone Hero didn't quit. Quit it yourself, then click Apply again."
                return
            }
            let offsets = Offsets(audio: audioOffset, video: videoOffset)
            do {
                try CloneHeroConfig.write(offsets, backup: true)
                current = offsets
                applied = true
                if let output { OffsetKeeper.shared.save(offsets, for: output) }
            } catch {
                applyError = error.localizedDescription
            }
        }
    }

    func openCloneHero() { CloneHeroConfig.open() }
}
