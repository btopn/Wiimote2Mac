import AppKit
import SwiftUI
import WiimoteCore
import WiimoteSystem

struct CalibrationView: View {
    @ObservedObject var session: CalibrationSession
    /// Only the connection, so this window isn't redrawn on every note.
    @ObservedObject var status: StatusModel

    static let size = CGSize(width: 460, height: 440)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepper
            Divider()
            Group {
                switch session.phase {
                case .intro: intro
                case .listening: listening
                case .readyToWatch: readyToWatch
                case .watching: watching
                case .results: results
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(20)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    // MARK: Step indicator

    private var stepper: some View {
        HStack(spacing: 8) {
            step(1, "Listen", done: session.audio != nil, active: [.intro, .listening].contains(session.phase))
            line
            step(2, "Watch", done: session.video != nil, active: [.readyToWatch, .watching].contains(session.phase))
            line
            step(3, "Apply", done: session.applied, active: session.phase == .results)
        }
    }

    private var line: some View { Rectangle().fill(.quaternary).frame(height: 1) }

    private func step(_ n: Int, _ title: String, done: Bool, active: Bool) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(done ? Color.green : active ? Color.accentColor : Color.primary.opacity(0.12))
                if done {
                    Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(.white)
                } else {
                    Text("\(n)").font(.caption.weight(.semibold)).foregroundStyle(active ? .white : .secondary)
                }
            }
            .frame(width: 20, height: 20)
            Text(title).font(.callout.weight(active ? .semibold : .regular))
                .foregroundStyle(active || done ? .primary : .secondary)
        }
        .fixedSize()
    }

    // MARK: Step 1

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dial in Clone Hero's timing").font(.title3.weight(.semibold))
            Text("Two short tests, about 15 seconds each. Hold the guitar the way you play and use the headphones or speakers you play with.")
                .fixedSize(horizontal: false, vertical: true)
            instruction("speaker.wave.2.fill", "First, listen", "You'll hear 4 low clicks, then 16 high ones. Strum on every high click, right on the beat.")
            Spacer()
            footer(primary: "Start listening test", action: session.startListening)
        }
    }

    private var listening: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 54))
                .foregroundStyle(Color.accentColor)
            Text("Strum on every click").font(.title2.weight(.semibold))
            Text("Close your eyes if it helps. Go by sound only.")
                .foregroundStyle(.secondary)
            strumCounter
            Spacer()
            HStack { Spacer(); cancelButton }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Step 2

    private var readyToWatch: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let audio = session.audio {
                Label("Listening test done (±\(Int(audio.spreadMs.rounded())) ms)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            }
            instruction("eye.fill", "Now, watch", "Notes will scroll down with no sound. Strum when each one sits right inside the white slot, like hitting a note in Clone Hero. The first 4 grey ones are a warm-up.")
            Spacer()
            footer(primary: "Start watching test", action: session.startWatching)
        }
    }

    private var watching: some View {
        VStack(spacing: 10) {
            NoteLane(start: session.watchStart.date, times: session.watchNoteTimes, countIn: CalibrationSession.countIn,
                     frozenAt: session.previewNoteTime)
                .frame(width: 200)
                .frame(maxHeight: .infinity)
            HStack {
                strumCounter
                Spacer()
                cancelButton
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Step 3

    private var results: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your offsets").font(.title3.weight(.semibold))
            offsetRow("Audio offset", value: $session.audioOffset, current: session.current?.audio,
                      detail: "Sound arrives \(ms(session.audio?.lagMs)) after it plays, including the guitar")
            offsetRow("Video offset", value: $session.videoOffset, current: session.current?.video,
                      detail: "Notes register \(ms(session.video?.lagMs)) after they touch the line")
            if let a = session.audio, let v = session.video, !(a.isSteady && v.isSteady) {
                Label("Your strums were spread out (±\(Int(max(a.spreadMs, v.spreadMs).rounded())) ms), so these numbers are rough. Try again for a better result.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            applyStatus
            HStack {
                Button("Start over", action: session.restart).buttonStyle(PillButtonStyle(prominent: false))
                Spacer()
                if session.applied {
                    Button("Open Clone Hero", action: session.openCloneHero)
                        .buttonStyle(PillButtonStyle(prominent: true))
                } else {
                    Button(applyTitle, action: session.apply)
                        .buttonStyle(PillButtonStyle(prominent: true))
                        .disabled(session.quittingCloneHero)
                        .opacity(session.quittingCloneHero ? 0.5 : 1)
                }
            }
        }
    }

    private var applyTitle: String {
        session.quittingCloneHero ? "Quitting Clone Hero…"
            : session.cloneHeroRunning ? "Quit Clone Hero & Apply" : "Apply to Clone Hero"
    }

    @ViewBuilder private var applyStatus: some View {
        if session.applied {
            Label("Saved to Clone Hero.", systemImage: "checkmark.circle.fill")
                .font(.callout).foregroundStyle(.green)
        } else if let error = session.applyError {
            Text(error).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        } else if session.cloneHeroRunning {
            Label("Clone Hero will quit first, because it would overwrite these when it closes. Reopen it after.",
                  systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func offsetRow(_ title: String, value: Binding<Int>, current: Int?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                if let current, current != value.wrappedValue {
                    Text("was \(current)").font(.caption).foregroundStyle(.secondary)
                }
                Text("\(value.wrappedValue) ms").font(.title3.monospacedDigit().weight(.semibold))
                    .frame(minWidth: 70, alignment: .trailing)
                HStack(spacing: 4) {
                    Button { value.wrappedValue -= 1 } label: { Image(systemName: "minus") }
                    Button { value.wrappedValue += 1 } label: { Image(systemName: "plus") }
                }
                .buttonStyle(PillButtonStyle(prominent: false))
                .help("Fine-tune by 1 ms")
            }
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    // MARK: Pieces

    private var strumCounter: some View {
        Text("Strums: \(session.strumCount)")
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)
    }

    private var cancelButton: some View {
        Button("Cancel", action: session.restart).buttonStyle(PillButtonStyle(prominent: false))
    }

    private func instruction(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accentColor).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder private func footer(primary: String, action: @escaping () -> Void) -> some View {
        if let problem = session.problem {
            Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
        if status.connection != .guitar {
            Label("Connect the guitar first.", systemImage: "exclamationmark.triangle.fill")
                .font(.callout).foregroundStyle(.orange)
        }
        HStack {
            Spacer()
            Button(primary, action: action)
                .buttonStyle(PillButtonStyle(prominent: true))
                .disabled(status.connection != .guitar)
                .opacity(status.connection == .guitar ? 1 : 0.5)
        }
    }

    private func ms(_ value: Double?) -> String {
        guard let value else { return "–" }
        return "\(Int(value.rounded())) ms"
    }
}

/// A single highway lane: notes fall to a strike line at a steady beat. Positions are worked out
/// from the frame's time, so a slow frame never shifts when a note reaches the line.
struct NoteLane: View {
    let start: Date
    let times: [Double]
    let countIn: Int
    /// Fixed time for rendering a still preview.
    var frozenAt: Double?

    static let speed = 380.0        // points per second

    var body: some View {
        TimelineView(.animation(paused: frozenAt != nil)) { context in
            Canvas { gc, size in
                let now = frozenAt ?? context.date.timeIntervalSince(start)
                let strikeY = size.height - 50
                let lane = CGRect(origin: .zero, size: size)
                gc.fill(Path(roundedRect: lane, cornerRadius: 10), with: .color(Color(white: 0.12)))
                gc.fill(Path(CGRect(x: 0, y: strikeY - 1, width: size.width, height: 2)), with: .color(.white.opacity(0.5)))
                // The target: a slot the note's exact shape, so "on the line" means centred in it.
                let target = CGRect(x: size.width / 2 - 38, y: strikeY - 14, width: 76, height: 28)
                gc.fill(Path(roundedRect: target, cornerRadius: 14), with: .color(Color(white: 0.12)))
                gc.stroke(Path(roundedRect: target, cornerRadius: 14), with: .color(.white.opacity(0.9)), lineWidth: 3)
                for (index, time) in times.enumerated() {
                    let y = strikeY - (time - now) * Self.speed
                    guard y > -30, y < size.height + 30 else { continue }
                    let rect = CGRect(x: size.width / 2 - 34, y: y - 10, width: 68, height: 20)
                    let warmUp = index < countIn
                    gc.fill(Path(roundedRect: rect, cornerRadius: 10),
                            with: .color(warmUp ? Color(white: 0.45) : Color(red: 0.25, green: 0.8, blue: 0.35)))
                    gc.stroke(Path(roundedRect: rect, cornerRadius: 10), with: .color(.white.opacity(0.85)), lineWidth: 2)
                }
            }
        }
    }
}

/// Owns the calibration window. A plain AppKit window rather than a SwiftUI scene, so that nothing
/// opens at launch in this menu-bar-only app.
@MainActor
final class CalibrationWindow: NSObject, NSWindowDelegate {
    static let shared = CalibrationWindow()

    private var window: NSWindow?
    private var session: CalibrationSession?

    func show(model: AppModel) {
        if window == nil {
            let session = CalibrationSession(model: model)
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: CalibrationView.size),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = "Calibrate for Clone Hero"
            window.contentViewController = NSHostingController(rootView: CalibrationView(session: session, status: model.status))
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
            self.session = session
            session.open()
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        session?.close()
        session = nil
        window = nil
    }
}
