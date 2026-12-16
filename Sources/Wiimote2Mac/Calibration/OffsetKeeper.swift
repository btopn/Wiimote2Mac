import AppKit
import WiimoteCore
import WiimoteSystem

/// Keeps Clone Hero's offsets matched to the speaker or headphones in use.
///
/// Remembers the calibrated offsets for each output. When the output changes while Clone Hero is
/// closed, the right ones are put in its settings straight away. While it's open that can't work
/// (it reads them at launch and saves over them when it quits), so the panel offers a restart.
@MainActor
final class OffsetKeeper: ObservableObject {
    static let shared = OffsetKeeper()

    @Published private(set) var output = AudioOutput.current()
    @Published private(set) var advice: OffsetProfiles.Advice = .none
    @Published private(set) var cloneHeroRunning = CloneHeroConfig.isRunning
    @Published private(set) var switching = false

    private static let storageKey = "OffsetProfiles"
    private var profiles: OffsetProfiles {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(profiles), forKey: Self.storageKey) }
    }
    /// The one output used the whole time Clone Hero has been open; nil if it changed or is unknown.
    private var outputWhilePlaying: String?

    private init() {
        profiles = UserDefaults.standard.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode(OffsetProfiles.self, from: $0) } ?? OffsetProfiles()
    }

    /// Starts watching the sound output and Clone Hero. Called once, at launch.
    func start() {
        AudioOutput.onChange { [weak self] in MainActor.assumeIsolated { self?.outputChanged() } }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == CloneHeroConfig.bundleID else { return }
                MainActor.assumeIsolated {
                    if name == NSWorkspace.didLaunchApplicationNotification { self?.cloneHeroOpened() } else { self?.cloneHeroClosed() }
                }
            }
        }
        refresh()
    }

    func saved(for output: AudioOutput) -> Offsets? { profiles.byOutput[output.uid]?.offsets }

    func save(_ offsets: Offsets, for output: AudioOutput) {
        profiles.save(offsets, output: output.uid, name: output.name)
        refresh()
    }

    /// Looks again at what Clone Hero has and what this output needs, and fixes it if that's safe.
    func refresh() {
        cloneHeroRunning = CloneHeroConfig.isRunning
        guard let output else { advice = .none; return }
        advice = profiles.advice(current: CloneHeroConfig.currentOffsets(), output: output.uid)
        if case let .switchTo(offsets, safe: true) = advice, !cloneHeroRunning,
           (try? CloneHeroConfig.write(offsets)) != nil {
            advice = .none
        }
    }

    /// The person asked for this output's offsets: closes Clone Hero if needed, writes them, reopens it.
    func switchNow() {
        guard case let .switchTo(offsets, _) = advice, !switching else { return }
        switching = true
        Task {
            let wasRunning = CloneHeroConfig.isRunning
            if await CloneHeroConfig.quit() {
                try? CloneHeroConfig.write(offsets)
                if wasRunning { CloneHeroConfig.open() }
            }
            switching = false
            refresh()
        }
    }

    private func outputChanged() {
        let now = AudioOutput.current()
        guard now != output else { return }
        if now?.uid != output?.uid { outputWhilePlaying = nil }
        output = now
        refresh()
    }

    private func cloneHeroOpened() {
        outputWhilePlaying = output?.uid
        refresh()
    }

    private func cloneHeroClosed() {
        let used = outputWhilePlaying
        outputWhilePlaying = nil
        cloneHeroRunning = false
        // A moment, in case its last settings write is still landing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            if let used, !self.switching { self.profiles.adopt(current: CloneHeroConfig.currentOffsets(), output: used) }
            self.refresh()
        }
    }
}
