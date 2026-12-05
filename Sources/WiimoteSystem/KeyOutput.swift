import ApplicationServices
import AppKit
import WiimoteCore

/// Where key events go. Keyboard emulation today; a virtual controller could implement this later.
public protocol KeyOutput {
    func post(_ event: KeyEvent)
}

public final class CGEventKeyOutput: KeyOutput {
    private let source = CGEventSource(stateID: .hidSystemState)
    private let tap: CGEventTapLocation

    public init(tap: CGEventTapLocation = .cghidEventTap) { self.tap = tap }

    public func post(_ event: KeyEvent) {
        guard let cgEvent = CGEvent(keyboardEventSource: source, virtualKey: event.keyCode, keyDown: event.down) else { return }
        // Never inherit modifier state (Fn, Shift, ...) from the system: a guitar press is always a bare key.
        cgEvent.flags = []
        cgEvent.post(tap: tap)
    }
}

public enum Accessibility {
    public static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to Privacy & Security > Accessibility.
    public static func prompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}

/// Diagnostic wrapper: records every key event with a millisecond timestamp before passing it on.
/// Enabled with the launch argument `-LogKeys YES`; writes to ~/Library/Logs/Wiimote2Mac/keys.log.
public final class LoggingKeyOutput: KeyOutput {
    private let wrapped: KeyOutput
    private let handle: FileHandle?
    private let start = Date()

    public init(wrapping wrapped: KeyOutput) {
        self.wrapped = wrapped
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Wiimote2Mac/keys.log")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = FileHandle(forWritingAtPath: url.path)
    }

    public func post(_ event: KeyEvent) {
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "?"
        handle?.write("\(ms) \(event.keyCode) \(event.down ? "down" : "up") front=\(front)\n".data(using: .utf8)!)
        wrapped.post(event)
    }
}

/// Sends strum keys a fixed few milliseconds late, and everything else at once.
///
/// People tend to strum a hair before their fingers finish landing. Measured on a real session,
/// about half of all chord strums had a fret settle 3–60 ms *after* the strum. Clone Hero showed
/// all the inputs but didn't count those chords. Holding the strum key back gives the frets that
/// head start. The release is held back by the same amount, so a strum's length is unchanged, and
/// the delay is constant, so it can be calibrated out in the game like any other input lag.
public final class DelayedStrumOutput: KeyOutput {
    private let wrapped: KeyOutput
    private let delay: TimeInterval
    private let strumKeys: Set<UInt16>
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void

    public init(wrapping wrapped: KeyOutput,
                delayMilliseconds: Int,
                strumKeys: Set<UInt16> = [KeyBindings.standard.strumUp, KeyBindings.standard.strumDown],
                schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                }) {
        self.wrapped = wrapped
        self.delay = Double(max(0, delayMilliseconds)) / 1000
        self.strumKeys = strumKeys
        self.schedule = schedule
    }

    public func post(_ event: KeyEvent) {
        guard delay > 0, strumKeys.contains(event.keyCode) else {
            wrapped.post(event)
            return
        }
        let wrapped = wrapped
        schedule(delay) { wrapped.post(event) }
    }
}
