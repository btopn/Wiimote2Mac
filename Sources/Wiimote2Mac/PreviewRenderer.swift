import SwiftUI
import WiimoteCore
import WiimoteSystem

/// Developer aid: `Wiimote2Mac -RenderPreviews <folder>` writes PNGs of the drawings and exits,
/// so their look can be checked without hardware.
@MainActor
enum PreviewRenderer {
    static func runIfRequested() {
        if let iconPath = UserDefaults.standard.string(forKey: "RenderIcon") {
            writePNG(AppIconView(), to: URL(fileURLWithPath: iconPath), scale: 1)
            exit(0)
        }
        guard let folder = UserDefaults.standard.string(forKey: "RenderPreviews") else { return }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        func write<V: View>(_ name: String, _ view: V, scale: CGFloat = 2) {
            writePNG(view, to: url.appendingPathComponent("\(name).png"), scale: scale)
        }
        let schemes = [(ColorScheme.light, "light", Color(white: 0.93)), (ColorScheme.dark, "dark", Color(white: 0.16))]

        // Whole-panel states, driven by feeding a stand-in transport the same reports a Wiimote sends.
        let status: [UInt8] = [0x20, 0, 0, 0x12, 0, 0, 0xc9]
        let statusBare: [UInt8] = [0x20, 0, 0, 0x10, 0, 0, 0xa0]
        let ack: [UInt8] = [0x22, 0, 0, 0x16, 0]
        let guitarID: [UInt8] = [0x21, 0, 0, 0x50, 0, 0xfa, 0, 0, 0xa4, 0x20, 0x01, 0x03] + [UInt8](repeating: 0, count: 10)
        func guitarReport(b4: UInt8, b5: UInt8, whammy: UInt8) -> [UInt8] {
            [0x35, 0, 0, 140, 115, 128, 0xe0, 0xe0, 0xff, whammy, b4, b5] + [UInt8](repeating: 0, count: 10)
        }
        func panel(_ name: String, accessibility: Bool = true, slowLink: Bool = false, _ drive: (PreviewTransport) -> Void) {
            let transport = PreviewTransport()
            let model = AppModel(transport: transport, output: PreviewOutput(), accessibilityCheck: { accessibility })
            drive(transport)
            if slowLink {
                for _ in 0..<5 {
                    transport.onReport?(guitarReport(b4: 0xff, b5: 0xff, whammy: 0xef))
                    model.tick()
                }
            }
            for (scheme, suffix, background) in schemes {
                write("panel-\(name)-\(suffix)",
                      PanelView(model: model, tracksVisibility: false)
                          .background(background, in: RoundedRectangle(cornerRadius: 12))
                          .environment(\.colorScheme, scheme))
            }
        }
        panel("not-connected") { _ in }
        panel("wiimote") { t in
            t.onAttach?(); t.onReport?(statusBare); t.onReport?([0x31, 0x01, 0x08, 128, 128, 128])
        }
        panel("guitar") { t in
            t.onAttach?(); t.onReport?(status); t.onReport?(ack); t.onReport?(ack); t.onReport?(guitarID)
            t.onReport?(guitarReport(b4: 0xbf, b5: 0x97, whammy: 0xf6))        // red + blue, strum down, whammy
        }
        panel("guitar-idle") { t in
            t.onAttach?(); t.onReport?(status); t.onReport?(ack); t.onReport?(ack); t.onReport?(guitarID)
            t.onReport?(guitarReport(b4: 0xff, b5: 0xff, whammy: 0xef))
        }
        panel("needs-accessibility", accessibility: false) { t in
            t.onAttach?(); t.onReport?(status); t.onReport?(ack); t.onReport?(ack); t.onReport?(guitarID)
            t.onReport?(guitarReport(b4: 0xff, b5: 0xff, whammy: 0xef))
        }

        panel("slow-link", slowLink: true) { t in
            t.onAttach?(); t.onReport?(status); t.onReport?(ack); t.onReport?(ack); t.onReport?(guitarID)
        }

        // Calibration screens, with a guitar connected so the Start buttons are live.
        let calTransport = PreviewTransport()
        let calModel = AppModel(transport: calTransport, output: PreviewOutput(), accessibilityCheck: { true })
        calTransport.onAttach?(); calTransport.onReport?(status); calTransport.onReport?(ack)
        calTransport.onReport?(ack); calTransport.onReport?(guitarID)
        let calibrationScreens: [(String, CalibrationSession.Phase)] =
            [("intro", .intro), ("lining-up", .liningUp), ("ready-to-play", .readyToPlay), ("playing", .playing), ("results", .results)]
        for (name, phase) in calibrationScreens {
            let session = CalibrationSession(model: calModel, previewPhase: phase)
            for (scheme, suffix, background) in schemes {
                write("calibration-\(name)-\(suffix)", CalibrationView(session: session, status: calModel.status)
                    .background(background).environment(\.colorScheme, scheme))
            }
        }

        for (scheme, suffix, background) in schemes {
            write("icons-\(suffix)", HStack(spacing: 14) {
                StatusIcon.glyph(.guitar)
                StatusIcon.glyph(.wiimote)
                StatusIcon.glyph(.noWiimote)
            }.scaleEffect(3).frame(width: 340, height: 80).background(background).environment(\.colorScheme, scheme))
        }
        write("banner", BannerView(), scale: 1)
        write("icon", AppIconView().scaleEffect(0.5).frame(width: 512, height: 512), scale: 1)
        exit(0)
    }

    private static func writePNG<V: View>(_ view: V, to url: URL, scale: CGFloat) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let tiff = renderer.nsImage?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: url)
    }
}

/// Stand-ins used only to draw the panel for screenshots.
private final class PreviewTransport: WiimoteTransport {
    var onAttach: (() -> Void)?
    var onDetach: (() -> Void)?
    var onReport: (([UInt8]) -> Void)?
    func start() {}
    func send(_ report: [UInt8]) {}
    func disconnect() {}
}

private struct PreviewOutput: KeyOutput {
    func post(_ event: KeyEvent) {}
}
