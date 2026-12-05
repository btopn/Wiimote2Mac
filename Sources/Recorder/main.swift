// Records real Wiimote input reports as test fixtures, walking the person through a timed list of
// things to press (printed and spoken). Usage: Recorder <guitar|wiimote> <output-file>
import Foundation
import WiimoteCore
import WiimoteSystem

setvbuf(stdout, nil, _IOLBF, 0)
let args = CommandLine.arguments
guard args.count == 3, ["guitar", "wiimote"].contains(args[1]) else {
    print("usage: Recorder <guitar|wiimote> <output-file>")
    exit(2)
}
let steps: [String] = args[1] == "guitar"
    ? ["rest", "green", "red", "yellow", "blue", "orange", "strum up", "strum down", "plus", "minus",
       "whammy", "flat", "neck raised", "flat again"]
    : ["rest", "left", "right", "up", "down", "A", "B", "minus", "home", "plus", "1", "2"]
let secondsPerStep = 4.0

var lines: [String] = []
var sequencer = ConnectionSequencer()
var stepIndex = -1
var lastKept: [UInt8] = []
var sinceKept = 0
var stepReports = 0
var announcedReady = false
var armed = false
let quiet = ProcessInfo.processInfo.environment["RECORDER_QUIET"] != nil
let transport = HIDTransport()

func say(_ text: String) {
    print(">>> \(text)")
    if quiet { return }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
    p.arguments = [text]
    try? p.run()
}

func nextStep() {
    if stepIndex >= 0 { print("    (\(Int(Double(stepReports) / secondsPerStep)) reports/s)") }
    stepIndex += 1
    stepReports = 0
    guard stepIndex < steps.count else {
        try! (lines.joined(separator: "\n") + "\n").write(toFile: args[2], atomically: true, encoding: .utf8)
        say("done")
        print("wrote \(lines.count) lines to \(args[2])")
        exit(0)
    }
    lines.append("# \(steps[stepIndex])")
    lastKept = []
    say(steps[stepIndex])
    DispatchQueue.main.asyncAfter(deadline: .now() + secondsPerStep) { nextStep() }
}

transport.onAttach = {
    print("Wiimote attached")
    sequencer.start().forEach(transport.send)
}
transport.onDetach = { print("Wiimote detached"); exit(1) }
transport.onReport = { bytes in
    guard let report = InputReport.parse(bytes) else { return }
    sequencer.handle(report).forEach(transport.send)
    guard case .data = report, sequencer.phase == .streaming else { return }
    let wantExt: ExtensionKind = args[1] == "guitar" ? .guitar : .none
    guard sequencer.ext == wantExt else {
        if !announcedReady { print("waiting: expected \(wantExt), have \(sequencer.ext)") ; announcedReady = true }
        return
    }
    if !armed {
        armed = true
        say(args[1] == "guitar" ? "Guitar ready. Follow the prompts." : "Wiimote ready. Follow the prompts.")
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { nextStep() }
        return
    }
    guard stepIndex >= 0 else { return }
    stepReports += 1
    // Keep every report whose non-accelerometer bytes changed, plus every 8th, to keep fixtures small.
    var key = bytes
    if bytes.first == 0x35 || bytes.first == 0x31, key.count >= 6 {
        key[1] &= 0x1f; key[2] &= 0x9f      // the spare button-byte bits carry accelerometer low bits
        key[3] = 0; key[4] = 0; key[5] = 0
    }
    sinceKept += 1
    if key != lastKept || sinceKept >= 8 {
        lastKept = key
        sinceKept = 0
        lines.append(bytes.map { String(format: "%02x", $0) }.joined(separator: " "))
    }
}
transport.start()
print("Looking for a Wiimote. If nothing happens, press any button on it (or the red sync button).")
DispatchQueue.main.asyncAfter(deadline: .now() + 60) { if !armed { print("No Wiimote attached after 60 s."); exit(1) } }
RunLoop.main.run()
