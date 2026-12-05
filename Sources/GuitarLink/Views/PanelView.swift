import SwiftUI
import WiimoteCore
import WiimoteSystem

struct PanelView: View {
    @ObservedObject var model: AppModel
    @State private var showingBindings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showingBindings {
                KeyBindingsView { showingBindings = false }
            } else {
                content
                if !model.accessibilityGranted { accessibilityRow }
                if model.connection == .guitar {
                    Text("Keys are paused while this panel is open.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                Divider()
                footer
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear { model.refreshAccessibility() }
        .background(PanelVisibilityReader { model.panelIsOpen = $0 })
    }

    @ViewBuilder private var content: some View {
        switch model.connection {
        case .noWiimote:
            NotConnectedView(model: model)
        case .wiimote:
            header("Wiimote")
            WiimoteView(buttons: model.buttons)
            caption("No guitar detected. Plug the Wiimote into the guitar.")
        case .guitar:
            header("Guitar")
            GuitarView(guitar: model.guitar, tilt: model.tilt)
        case .unsupportedAccessory:
            header("Wiimote")
            WiimoteView(buttons: model.buttons)
            caption("This accessory isn't supported yet.")
        }
    }

    private func header(_ title: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline)
            Spacer()
            Text(model.batteryPercent.map { "Connected · \($0)%" } ?? "Connected")
                .font(.caption)
                .foregroundStyle(.green)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
    }

    private var accessibilityRow: some View {
        HStack {
            Text("Allow GuitarLink to send key presses")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Open settings") {
                model.requestAccessibility()
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .controlSize(.small)
        }
        .padding(8)
        .background(.yellow.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
    }

    private var footer: some View {
        HStack {
            Button("Key bindings") { showingBindings = true }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .buttonStyle(.plain)
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

private struct NotConnectedView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Connect your Wiimote").font(.headline)
            step(1, "Press the red sync button on your Wiimote. It's under the battery cover, and the lights start blinking.")
            step(2, "Then click Pair below.")

            switch model.pairing {
            case .scanning:
                progress("Looking for your Wiimote…", canCancel: true)
            case .pairing:
                progress("Pairing…", canCancel: false)
            case .connecting, .done:
                progress("Connecting…", canCancel: false)
            case .idle:
                pairButton
            case let .failed(message):
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                pairButton
            }
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(number)")
                .font(.callout.weight(.semibold))
                .frame(width: 20, height: 20)
                .background(.quaternary, in: Circle())
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var pairButton: some View {
        Button { model.pair() } label: { Text("Pair").frame(maxWidth: .infinity) }
            .controlSize(.large)
            .padding(.top, 4)
    }

    private func progress(_ text: String, canCancel: Bool) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).font(.callout)
            Spacer()
            if canCancel { Button("Cancel") { model.cancelPairing() }.controlSize(.small) }
        }
        .padding(.top, 4)
    }
}

/// Reports whether the panel's window is actually on screen. `onAppear`/`onDisappear` are not a
/// safe signal for a menu-bar window: if "closed" were ever missed, keys would stay paused for good.
/// So this asks the window itself, twice a second and whenever it moves in or out of a window.
private struct PanelVisibilityReader: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) { view.onChange = onChange }

    static func dismantleNSView(_ view: ProbeView, coordinator: ()) {
        view.onChange?(false)       // the panel's view is going away: it is certainly not open
    }

    final class ProbeView: NSView {
        var onChange: ((Bool) -> Void)?
        private var timer: Timer?
        private var last: Bool?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if timer == nil {
                let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.report() }
                RunLoop.main.add(timer, forMode: .common)
                self.timer = timer
            }
            report()
        }

        private func report() {
            let visible = window?.isVisible ?? false
            guard visible != last else { return }
            last = visible
            onChange?(visible)
        }

        deinit { timer?.invalidate() }
    }
}
