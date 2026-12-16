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
        let output = CGEventKeyOutput()
        guard let trace else { return output }
        return TracingKeyOutput(wrapping: output, trace: trace)
    }

    init() {
        PreviewRenderer.runIfRequested()
        OffsetKeeper.shared.start()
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
        Image(nsImage: StatusIcon.image(for: status.connection))
            .accessibilityLabel(StatusIcon.accessibilityLabel(for: status.connection))
    }
}
