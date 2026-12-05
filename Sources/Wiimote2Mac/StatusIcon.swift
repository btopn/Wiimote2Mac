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
        case .guitarConnected: return "Wiimote2Mac: guitar connected"
        case .wiimoteConnected: return "Wiimote2Mac: Wiimote connected, no guitar"
        case .disconnected: return "Wiimote2Mac: no Wiimote connected"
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

/// The Les Paul silhouette from the panel drawing, shrunk to menu-bar size: headstock upper left,
/// body lower right.
private struct GuitarGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var guitar = LesPaulBody().path(in: .zero)
        guitar.addRect(CGRect(x: 34, y: 49, width: 146, height: 18))        // neck
        guitar.addPath(Headstock().path(in: .zero))
        // The drawing's own space is 288 wide and centred on (144, 58).
        let transform = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .rotated(by: -3 * .pi / 4)
            .scaledBy(x: -0.074, y: 0.074)
            .translatedBy(x: -150, y: -58)
        return guitar.applying(transform)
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
