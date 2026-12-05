import SwiftUI
import WiimoteCore
import WiimoteSystem

/// Developer aid: `Wiimote2Mac -RenderPreviews <folder>` writes PNGs of the drawings and exits,
/// so their look can be checked without hardware.
@MainActor
enum PreviewRenderer {
    static func runIfRequested() {
        if let iconPath = UserDefaults.standard.string(forKey: "RenderIcon") {
            let renderer = ImageRenderer(content: AppIconView())
            renderer.scale = 1
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: iconPath))
            }
            exit(0)
        }
        guard let folder = UserDefaults.standard.string(forKey: "RenderPreviews") else { return }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)

        func write<V: View>(_ name: String, _ view: V, scale: CGFloat = 2) {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
            try? png.write(to: url.appendingPathComponent("\(name).png"))
        }

        // Whole-panel states, driven by feeding a stand-in transport the same reports a Wiimote sends.
        let status: [UInt8] = [0x20, 0, 0, 0x12, 0, 0, 0xc9]
        let statusBare: [UInt8] = [0x20, 0, 0, 0x10, 0, 0, 0xa0]
        let ack: [UInt8] = [0x22, 0, 0, 0x16, 0]
        let guitarID: [UInt8] = [0x21, 0, 0, 0x50, 0, 0xfa, 0, 0, 0xa4, 0x20, 0x01, 0x03] + [UInt8](repeating: 0, count: 10)
        func guitarReport(b4: UInt8, b5: UInt8, whammy: UInt8) -> [UInt8] {
            [0x35, 0, 0, 140, 115, 128, 0xe0, 0xe0, 0xff, whammy, b4, b5] + [UInt8](repeating: 0, count: 10)
        }
        func panel(_ name: String, accessibility: Bool = true, _ drive: (PreviewTransport) -> Void) {
            let transport = PreviewTransport()
            let model = AppModel(transport: transport, output: PreviewOutput(), accessibilityCheck: { accessibility })
            drive(transport)
            for (scheme, suffix) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
                let background = scheme == .light ? Color(white: 0.93) : Color(white: 0.16)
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

        for (scheme, suffix) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let background = scheme == .light ? Color(white: 0.93) : Color(white: 0.16)
            write("icons-\(suffix)", HStack(spacing: 14) {
                StatusIcon.glyph(.guitarConnected)
                StatusIcon.glyph(.wiimoteConnected)
                StatusIcon.glyph(.disconnected)
            }.scaleEffect(3).frame(width: 240, height: 70).background(background).environment(\.colorScheme, scheme))
        }
        write("banner", BannerView(), scale: 1)
        write("icon", AppIconView().scaleEffect(0.5).frame(width: 512, height: 512), scale: 1)
        write("key-bindings", KeyBindingsView {}.padding(16).frame(width: PanelView.size.width, height: PanelView.size.height, alignment: .top).background(Color(white: 0.93)))
        exit(0)
    }
}

/// Stand-ins used only to draw the panel for screenshots.
private final class PreviewTransport: WiimoteTransport {
    var onAttach: (() -> Void)?
    var onDetach: (() -> Void)?
    var onReport: (([UInt8]) -> Void)?
    func start() {}
    func send(_ report: [UInt8]) {}
}

private struct PreviewOutput: KeyOutput {
    func post(_ event: KeyEvent) {}
}
