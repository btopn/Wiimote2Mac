import SwiftUI
import WiimoteSystem

/// The menu-bar icon. It is drawn in colour (not as a template) so it can show status at a glance:
/// a green guitar when the guitar is ready, a green Wiimote when only the Wiimote is connected,
/// and a red Wiimote with a slash through it when nothing is connected. Shape and slash carry the
/// meaning too, so it doesn't rely on telling red from green.
enum StatusIcon {
    enum Kind: Hashable {
        case guitarConnected, wiimoteConnected, disconnected
    }

    static func kind(for connection: AppModel.Connection) -> Kind {
        switch connection {
        case .guitar: return .guitarConnected
        case .wiimote, .unsupportedAccessory: return .wiimoteConnected
        case .noWiimote: return .disconnected
        }
    }

    static func accessibilityLabel(for kind: Kind) -> String {
        switch kind {
        case .guitarConnected: return "GuitarLink: guitar connected"
        case .wiimoteConnected: return "GuitarLink: Wiimote connected, no guitar"
        case .disconnected: return "GuitarLink: no Wiimote connected"
        }
    }

    static let green = Color(red: 0.16, green: 0.70, blue: 0.30)
    static let red = Color(red: 0.90, green: 0.22, blue: 0.20)

    @MainActor private static var cache: [Kind: NSImage] = [:]

    @MainActor static func image(for kind: Kind) -> NSImage {
        if let cached = cache[kind] { return cached }
        let renderer = ImageRenderer(content: glyph(kind))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: 22, height: 18))
        image.isTemplate = false
        cache[kind] = image
        return image
    }

    @ViewBuilder static func glyph(_ kind: Kind) -> some View {
        switch kind {
        case .guitarConnected:
            GuitarGlyph().fill(green).frame(width: 22, height: 18)
        case .wiimoteConnected:
            WiimoteGlyph(color: green, slashed: false).frame(width: 22, height: 18)
        case .disconnected:
            WiimoteGlyph(color: red, slashed: true).frame(width: 22, height: 18)
        }
    }
}

/// A small guitar silhouette lying on a diagonal: body at lower left, headstock at upper right.
private struct GuitarGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var shape = Path()
        shape.addEllipse(in: CGRect(x: -6.5, y: -5.5, width: 13, height: 11))          // lower bout
        shape.addEllipse(in: CGRect(x: 2.5, y: -4, width: 8, height: 8))                // upper bout
        shape.addRoundedRect(in: CGRect(x: 8, y: -1.4, width: 12, height: 2.8), cornerSize: CGSize(width: 1, height: 1))   // neck
        shape.addRoundedRect(in: CGRect(x: 19, y: -2.4, width: 4.5, height: 4.8), cornerSize: CGSize(width: 1.2, height: 1.2)) // headstock
        let transform = CGAffineTransform(translationX: rect.midX - 4.2, y: rect.midY + 3.4)
            .rotated(by: -.pi / 5.2)
            .scaledBy(x: 0.72, y: 0.72)
        return shape.applying(transform)
    }
}

/// A small upright Wiimote: body with the d-pad and A button knocked out.
private struct WiimoteGlyph: View {
    let color: Color
    let slashed: Bool

    var body: some View {
        Canvas { context, size in
            let body = CGRect(x: size.width / 2 - 3.6, y: 0.5, width: 7.2, height: size.height - 1)
            var shape = Path(roundedRect: body, cornerRadius: 2)
            // Knock-outs (even-odd): d-pad cross and A button
            shape.addRect(CGRect(x: body.midX - 0.7, y: body.minY + 2.0, width: 1.4, height: 4.2))
            shape.addRect(CGRect(x: body.midX - 2.1, y: body.minY + 3.4, width: 4.2, height: 1.4))
            shape.addEllipse(in: CGRect(x: body.midX - 1.5, y: body.minY + 7.6, width: 3, height: 3))
            context.fill(shape, with: .color(color), style: FillStyle(eoFill: true))

            if slashed {
                var slash = Path()
                slash.move(to: CGPoint(x: 3, y: size.height - 2))
                slash.addLine(to: CGPoint(x: size.width - 3, y: 2))
                context.stroke(slash, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
        }
    }
}

#Preview("Menu bar icons") {
    HStack(spacing: 16) {
        StatusIcon.glyph(.guitarConnected)
        StatusIcon.glyph(.wiimoteConnected)
        StatusIcon.glyph(.disconnected)
    }
    .padding()
    .scaleEffect(4)
    .frame(width: 400, height: 160)
}
