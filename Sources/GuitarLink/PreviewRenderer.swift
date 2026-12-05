import SwiftUI
import WiimoteCore

/// Developer aid: `GuitarLink -RenderPreviews <folder>` writes PNGs of the drawings and exits,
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

        let chord = GuitarState(frets: [.red, .blue], strumUp: false, strumDown: true, plus: false, minus: false, whammy: 22)
        for (scheme, suffix) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let background = scheme == .light ? Color(white: 0.95) : Color(white: 0.17)
            func save<V: View>(_ name: String, _ view: V) {
                let content = view.padding(16).background(background).environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
                try? png.write(to: url.appendingPathComponent("\(name)-\(suffix).png"))
            }
            save("guitar-idle", GuitarView(guitar: .idle, tilt: false))
            save("guitar-playing", GuitarView(guitar: chord, tilt: true))
            save("wiimote-idle", WiimoteView(buttons: []))
            save("wiimote-pressed", WiimoteView(buttons: [.a, .left, .b, .one]))
            save("icons", HStack(spacing: 14) {
                StatusIcon.glyph(.guitarConnected)
                StatusIcon.glyph(.wiimoteConnected)
                StatusIcon.glyph(.disconnected)
            }.scaleEffect(3).frame(width: 240, height: 70))
        }
        exit(0)
    }
}
