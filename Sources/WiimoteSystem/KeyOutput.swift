import ApplicationServices
import Foundation
import WiimoteCore

/// Where key events go. Keyboard emulation today; a virtual controller could implement this later.
public protocol KeyOutput {
    func post(_ event: KeyEvent)
}

public final class CGEventKeyOutput: KeyOutput {
    private let source = CGEventSource(stateID: .hidSystemState)

    public init() {}

    public func post(_ event: KeyEvent) {
        guard let cgEvent = CGEvent(keyboardEventSource: source, virtualKey: event.keyCode, keyDown: event.down) else { return }
        // Never inherit modifier state (Fn, Shift, ...) from the system: a guitar press is always a bare key.
        cgEvent.flags = []
        cgEvent.post(tap: .cghidEventTap)
    }
}

public enum Accessibility {
    public static var isGranted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that sends the user to Privacy & Security > Accessibility.
    ///
    /// Only called while the app is not trusted. A grant made for an older build of an ad hoc signed
    /// app stays listed in Settings with its toggle on, but no longer applies to this build, so the
    /// user sees "already allowed" while key presses are refused. Clearing this app's entry first
    /// makes the prompt add a fresh one that actually belongs to the running build.
    public static func prompt() {
        resetStaleGrant()
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private static func resetStaleGrant() {
        guard let bundleID = Bundle.main.bundleIdentifier else { return }
        let tccutil = Process()
        tccutil.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        tccutil.arguments = ["reset", "Accessibility", bundleID]
        tccutil.standardOutput = FileHandle.nullDevice
        tccutil.standardError = FileHandle.nullDevice
        do {
            try tccutil.run()
            tccutil.waitUntilExit()
        } catch {}
    }
}
