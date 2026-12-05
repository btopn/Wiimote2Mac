// Diagnostic: what does an app receive when Wiimote2Mac-style synthetic keys are HELD?
// Holds A for 1.6 s and strums Down three times during the hold, then the same with K, then A+S.
// Logs every key event (including auto-repeats) to ~/Library/Logs/Wiimote2Mac/echo.log. Exits by itself.
import AppKit

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Wiimote2Mac/echo.log")
try? FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
FileManager.default.createFile(atPath: logURL.path, contents: nil)
let handle = FileHandle(forWritingAtPath: logURL.path)
func log(_ s: String) { handle?.write((s + "\n").data(using: .utf8)!) }

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 420, height: 140),
                      styleMask: [.titled], backing: .buffered, defer: false)
window.title = "Wiimote2Mac key test (closes by itself)"
// A real text view, so the system's press-and-hold accent picker behaves as it would in an app with text input.
let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 420, height: 140))
window.contentView = text
window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(text)
app.activate(ignoringOtherApps: true)

var received: [String] = []
NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { event in
    let kind = event.type == .keyDown ? (event.isARepeat ? "repeat" : "down") : "up"
    received.append("\(kind)\(event.keyCode)")
    return event          // let the text view handle it, as a real app would
}

let hid = CGEventSource(stateID: .hidSystemState)
func post(_ code: CGKeyCode, _ down: Bool) {
    guard let e = CGEvent(keyboardEventSource: hid, virtualKey: code, keyDown: down) else { return }
    e.flags = []
    e.post(tap: .cghidEventTap)
}

let tests: [(String, [CGKeyCode])] = [("hold A (green)", [0]), ("hold K (blue)", [40]), ("hold A+S (green+red)", [0, 1])]

func run(_ index: Int) {
    guard index < tests.count else { exit(0) }
    let (name, keys) = tests[index]
    received = []
    text.string = ""
    keys.forEach { post($0, true) }
    for (i, at) in [0.5, 0.9, 1.3].enumerated() {
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { post(125, true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + at + 0.08) { post(125, false); _ = i }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
        keys.forEach { post($0, false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let strums = received.filter { $0 == "down125" }.count
            let repeats = received.filter { $0.hasPrefix("repeat") }.count
            log("\(name) | strum key-downs received \(strums)/3 | auto-repeats \(repeats) | text typed: '\(text.string)' | \(received.joined(separator: " "))")
            run(index + 1)
        }
    }
}

func begin(_ tries: Int) {
    if app.isActive && window.isKeyWindow { log("window is key"); run(0) }
    else if tries > 0 {
        app.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { begin(tries - 1) }
    } else { log("ABORT: could not become the key window"); exit(1) }
}
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { begin(10) }
app.run()
