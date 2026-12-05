import SwiftUI
import WiimoteSystem

@main
struct Wiimote2MacApp: App {
    private static let trace: TraceRecorder? = {
        guard UserDefaults.standard.bool(forKey: "Trace") else { return nil }
        let trace = TraceRecorder()
        trace.start()
        return trace
    }()

    /// Input runs on its own high-priority queue so that nothing the UI does can delay a key press.
    private static let inputQueue = DispatchQueue(label: "dev.wiimote2mac.input", qos: .userInteractive)

    /// Held for the life of the app: without it macOS may put a menu-bar-only app to sleep (App Nap)
    /// while a full-screen game is in front, which is exactly when timing matters.
    private static let activity = ProcessInfo.processInfo.beginActivity(
        options: [.userInitiated, .latencyCritical], reason: "Low-latency game controller input")

    /// A plain property, not a StateObject: the scene must not be re-evaluated on every note.
    /// The views that need live state observe the model themselves.
    private let model: AppModel = {
        _ = Wiimote2MacApp.activity
        let model = AppModel(transport: HIDTransport(queue: Wiimote2MacApp.inputQueue),
                             output: Wiimote2MacApp.makeOutput(),
                             trace: Wiimote2MacApp.trace,
                             input: { work in Wiimote2MacApp.inputQueue.async(execute: work) },
                             ui: { work in DispatchQueue.main.async(execute: work) })
        model.startHousekeeping()
        return model
    }()

    private static func makeOutput() -> KeyOutput {
        // Order matters: the log sits innermost so it records the moment each key is really sent.
        var output: KeyOutput = CGEventKeyOutput()
        if let trace { output = TracingKeyOutput(wrapping: output, trace: trace) }
        if UserDefaults.standard.bool(forKey: "LogKeys") { output = LoggingKeyOutput(wrapping: output) }
        let strumDelay = UserDefaults.standard.integer(forKey: "StrumDelayMs")     // experimental; 0 = off
        if strumDelay > 0 { output = DelayedStrumOutput(wrapping: output, delayMilliseconds: strumDelay) }
        return output
    }

    init() {
        PreviewRenderer.runIfRequested()
        if let path = UserDefaults.standard.string(forKey: "LinkInfo") {      // diagnostic: write link details and quit
            var text = LinkDiagnostics.describe()
            let handle = UserDefaults.standard.integer(forKey: "LinkHandle")
            if handle > 0 {
                text += "\n" + LinkDiagnostics.sniffReport(handle: UInt16(handle),
                                                          exitSniff: UserDefaults.standard.bool(forKey: "ExitSniff"),
                                                          forbidSniff: UserDefaults.standard.bool(forKey: "ForbidSniff"))
            }
            try? text.write(toFile: path, atomically: true, encoding: .utf8)
            exit(0)
        }
        if UserDefaults.standard.bool(forKey: "HighPriorityLink") {           // experimental; off by default
            let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Wiimote2Mac/link.log")
            FileManager.default.createFile(atPath: url.path, contents: nil)
            let handle = FileHandle(forWritingAtPath: url.path)
            let timer = Timer(timeInterval: 5, repeats: true) { _ in
                handle?.write((LinkTuning.setHighPriority(true) + "\n").data(using: .utf8)!)
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(model: model)
        } label: {
            StatusLabel(status: model.status)
        }
        .menuBarExtraStyle(.window)
    }
}

/// The menu-bar icon. Observes only the connection status, so it is redrawn when a Wiimote or
/// guitar connects or disconnects and at no other time.
private struct StatusLabel: View {
    @ObservedObject var status: StatusModel

    var body: some View {
        let kind = StatusIcon.kind(for: status.connection)
        Image(nsImage: StatusIcon.image(for: kind))
            .accessibilityLabel(StatusIcon.accessibilityLabel(for: kind))
    }
}
