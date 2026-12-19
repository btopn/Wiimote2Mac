import SwiftUI
import WiimoteCore
import WiimoteSystem

struct PanelView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var offsets = OffsetKeeper.shared
    /// Off only when rendering the panel to an image, where there is no window to watch.
    var tracksVisibility = true

    /// One size for every state. A menu-bar window that changes height between states is left with
    /// blank bands above and below its content, so each state is laid out to fill the same space.
    static let size = CGSize(width: 320, height: 338)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                content
                Spacer(minLength: 0)
            }
            // Shown only until the permission is granted, so it sits over the drawing instead of
            // making every state taller to leave room for it.
            .overlay(alignment: .bottom) {
                if !model.accessibilityGranted { accessibilityRow }
                else if model.linkIsSlow { slowLinkRow }
                else if tracksVisibility { offsetsRow }
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .onAppear { model.refreshAccessibility() }
        .background {
            if tracksVisibility {
                PanelVisibilityReader { visible in
                    model.panelIsOpen = visible
                    if visible { offsets.refresh() }
                }
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.connection {
        case .noWiimote:
            NotConnectedView(model: model)
        case .wiimote:
            header
            WiimoteView(buttons: model.buttons)
            caption("No guitar detected. Plug the Wiimote into the guitar.")
        case .guitar:
            header
            GuitarView(guitar: model.guitar, tilt: model.tilt)
        case .unsupportedAccessory:
            header
            WiimoteView(buttons: model.buttons)
            caption("This accessory isn't supported yet.")
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 6) {
            Circle().fill(Color.green).frame(width: 8, height: 8)
                .accessibilityLabel("Connected")
            if let percent = model.batteryPercent {
                Image(systemName: percent > 60 ? "battery.100percent" : percent > 25 ? "battery.50percent" : "battery.25percent")
                    .font(.caption)
                    .padding(.leading, 2)
                Text("\(percent)%").font(.caption)
            }
            Spacer()
            Button("Disconnect") { model.disconnect() }
                .buttonStyle(PillButtonStyle(prominent: false))
                .help("Disconnect and switch off the Wiimote to save its batteries")
                .padding(.leading, 4)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .contain)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .multilineTextAlignment(.center)
    }

    private var accessibilityRow: some View {
        notice("Allow Wiimote2Mac to send key presses", button: "Open settings") {
            model.requestAccessibility()
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Comes before the offsets row: calibrating on a slow link would only save the lateness.
    private var slowLinkRow: some View {
        notice("The guitar is lagging. Try 5\u{a0}GHz Wi-Fi.", button: "Wi-Fi settings") {
            if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Shown when Clone Hero's timing is for a different speaker or headphones than the ones in use.
    @ViewBuilder private var offsetsRow: some View {
        let name = offsets.output?.name ?? "this output"
        switch offsets.advice {
        case .none:
            EmptyView()
        case .switchTo:
            notice("Clone Hero's timing isn't set for \(name)",
                   button: offsets.switching ? "Switching…" : offsets.cloneHeroRunning ? "Restart game" : "Switch",
                   action: offsets.switchNow)
                .disabled(offsets.switching)
        case .notCalibrated:
            if model.connection == .guitar {
                notice("\(name) isn't calibrated yet", button: "Calibrate") { CalibrationWindow.shared.show(model: model) }
            }
        }
    }

    private func notice(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.callout)
            Text(text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(button, action: action)
                .buttonStyle(PillButtonStyle(prominent: false))
                .fixedSize()
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.6)))
    }

    private var footer: some View {
        HStack {
            if model.connection == .guitar {
                Button("Calibrate") { CalibrationWindow.shared.show(model: model) }
                    .help("Measure your sound and screen delay and set Clone Hero's offsets")
                Spacer()
                Text("Keys paused while open").font(.caption2).foregroundStyle(.tertiary)
            }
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
            step(1, "Press the red sync button under the Wiimote's battery cover. Its lights start blinking.")
            step(2, "Then click Pair below.")

            if case .failed = model.pairing {
                Spacer(minLength: 0)        // the message takes the drawing's place
            } else {
                SyncHintView()
                    .scaleEffect(0.72)
                    .frame(maxWidth: .infinity)
                    .frame(height: 92)
                Spacer(minLength: 0)
            }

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
            .buttonStyle(PillButtonStyle(prominent: true))
    }

    private func progress(_ text: String, canCancel: Bool) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).font(.callout)
            Spacer()
            if canCancel { Button("Cancel") { model.cancelPairing() }.buttonStyle(PillButtonStyle(prominent: false)) }
        }
        .frame(height: 28)
    }
}

/// The back of a Wiimote with its battery cover off, showing where the red sync button is.
private struct SyncHintView: View {
    private let shell = Color(white: 0.96)
    private let edge = Color(white: 0.62)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11).fill(shell)
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(edge, lineWidth: 1.5))
                .frame(width: 58, height: 124)
            // Battery bay
            RoundedRectangle(cornerRadius: 4).fill(Color(white: 0.84))
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(edge, lineWidth: 0.75))
                .frame(width: 44, height: 70).offset(y: 16)
            ForEach(0..<2, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.72))
                    .frame(width: 17, height: 50).offset(x: i == 0 ? -10 : 10, y: 24)
            }
            // Sync button, just above the batteries
            Circle().stroke(Color.red.opacity(0.35), lineWidth: 5).frame(width: 20, height: 20).offset(x: -12, y: -12)
            Circle().fill(Color.red).frame(width: 9, height: 9).offset(x: -12, y: -12)
            // Trigger outline at the top
            RoundedRectangle(cornerRadius: 5).stroke(edge, lineWidth: 1).frame(width: 30, height: 22).offset(y: -44)

            // Label sits clear of the Wiimote, to its left, pointing in at the button.
            HStack(spacing: 4) {
                Text("Sync").font(.title3.weight(.semibold))
                Image(systemName: "arrow.right").font(.callout.weight(.semibold))
            }
            .foregroundStyle(Color.primary.opacity(0.85))
            .fixedSize()
            .offset(x: -72, y: -12)
        }
        .accessibilityElement()
        .accessibilityLabel("The sync button is the small red button under the battery cover")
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

/// Buttons drawn entirely in SwiftUI, so they look the same everywhere, including in rendered screenshots.
struct PillButtonStyle: ButtonStyle {
    let prominent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .body.weight(.semibold) : .caption.weight(.medium))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.vertical, prominent ? 8 : 4)
            .padding(.horizontal, prominent ? 12 : 10)
            .background(prominent ? Color.accentColor : Color.primary.opacity(0.10),
                        in: RoundedRectangle(cornerRadius: prominent ? 8 : 6))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
