import AppKit
import WiimoteCore

/// Clone Hero's settings file, as far as calibration needs it.
enum CloneHeroConfig {
    static let bundleID = "com.srylain.CloneHero"

    enum ApplyError: LocalizedError {
        case notFound, running

        var errorDescription: String? {
            switch self {
            case .notFound: "Couldn't find Clone Hero's settings.ini. Open Clone Hero once, quit it, and try again."
            case .running: "Quit Clone Hero first. It saves its own settings when it quits and would undo this."
            }
        }
    }

    static var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Clone Hero keeps its settings in a "Clone Hero" folder in the home folder; older versions
    /// used Documents.
    static var settingsURL: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [home.appendingPathComponent("Clone Hero/settings.ini"),
                home.appendingPathComponent("Documents/Clone Hero/settings.ini")]
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func currentOffsets() -> Offsets? {
        guard let url = settingsURL, let text = try? String(contentsOf: url, encoding: .utf8),
              let found = CloneHeroINI.offsets(in: text) else { return nil }
        return Offsets(audio: found.audio, video: found.video)
    }

    /// Writes the two offsets. With `backup`, a copy of the file as it was is kept next to it.
    static func write(_ offsets: Offsets, backup: Bool = false) throws {
        guard !isRunning else { throw ApplyError.running }
        guard let url = settingsURL else { throw ApplyError.notFound }
        let text = try String(contentsOf: url, encoding: .utf8)
        if backup {
            let copy = url.deletingLastPathComponent().appendingPathComponent("settings.ini.before-calibration")
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: url, to: copy)
        }
        try CloneHeroINI.setting(audio: offsets.audio, video: offsets.video, in: text)
            .write(to: url, atomically: true, encoding: .utf8)
    }

    /// Asks Clone Hero to quit and waits until it has. False if it's still open after ten seconds.
    @MainActor static func quit() async -> Bool {
        guard isRunning else { return true }
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).forEach { $0.terminate() }
        for _ in 0..<40 {
            try? await Task.sleep(for: .milliseconds(250))
            if !isRunning {
                // A moment more, in case its last settings write is still landing.
                try? await Task.sleep(for: .milliseconds(500))
                return true
            }
        }
        return false
    }

    static func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}
