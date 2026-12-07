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

    static func currentOffsets() -> (audio: Int, video: Int)? {
        guard let url = settingsURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return CloneHeroINI.offsets(in: text)
    }

    /// Writes the two offsets, keeping a copy of the file as it was next to it.
    static func apply(audio: Int, video: Int) throws {
        guard !isRunning else { throw ApplyError.running }
        guard let url = settingsURL else { throw ApplyError.notFound }
        let text = try String(contentsOf: url, encoding: .utf8)
        let backup = url.deletingLastPathComponent().appendingPathComponent("settings.ini.before-calibration")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.copyItem(at: url, to: backup)
        try CloneHeroINI.setting(audio: audio, video: video, in: text).write(to: url, atomically: true, encoding: .utf8)
    }
}
