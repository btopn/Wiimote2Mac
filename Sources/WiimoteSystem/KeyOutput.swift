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
    public static func prompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
}
