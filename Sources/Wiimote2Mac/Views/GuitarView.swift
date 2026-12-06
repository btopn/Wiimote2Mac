import SwiftUI
import WiimoteCore

/// A drawing of the Guitar Hero Les Paul for Wii: black single-cutaway body with white binding,
/// the strum bar in the middle of the body, plus/minus in their figure-eight housing, the whammy
/// bar, and the five coloured frets up by the headstock. Controls brighten while they are held.
struct GuitarView: View {
    let guitar: GuitarState
    let tilt: Bool

    private let gloss = Color(white: 0.09)
    private let matte = Color(white: 0.17)
    private let outline = Color(white: 0.50)
    private let binding = Color(white: 0.95)
    private let hardware = Color(white: 0.30)

    private static let fretColors: [(Frets, Color)] = [
        (.green, Color(red: 0.10, green: 0.70, blue: 0.50)),
        (.red, Color(red: 0.86, green: 0.16, blue: 0.22)),
        (.yellow, Color(red: 0.98, green: 0.82, blue: 0.10)),
        (.blue, Color(red: 0.13, green: 0.36, blue: 0.90)),
        (.orange, Color(red: 0.98, green: 0.42, blue: 0.10)),
    ]

    /// Whammy reads about 15 at rest and 26 fully pressed.
    private var whammyFraction: CGFloat {
        min(1, max(0, (CGFloat(guitar.whammy) - 15) / 11))
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                // Neck with fret lines, then the headstock
                Rectangle().fill(matte)
                    .overlay(Rectangle().stroke(outline, lineWidth: 1))
                    .frame(width: 150, height: 20).position(x: 109, y: 58)
                ForEach(0..<4, id: \.self) { i in
                    Rectangle().fill(outline.opacity(0.6)).frame(width: 1, height: 18).position(x: 150 + CGFloat(i) * 8, y: 58)
                }
                Headstock().fill(gloss).overlay(Headstock().stroke(outline, lineWidth: 1))
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(hardware).frame(width: 4, height: 4).position(x: 11 + CGFloat(i) * 7, y: 46.5)
                    Circle().fill(hardware).frame(width: 4, height: 4).position(x: 11 + CGFloat(i) * 7, y: 69.5)
                }

                // Body: gloss black with the white binding running round its edge
                LesPaulBody().fill(gloss)
                LesPaulBody().stroke(binding, lineWidth: 3.2).clipShape(LesPaulBody())
                LesPaulBody().stroke(outline, lineWidth: 0.75)
                Rectangle().fill(gloss).frame(width: 7, height: 17).position(x: 180, y: 58)     // neck heel: no binding across the joint

                // Frets, green nearest the headstock
                ForEach(Array(Self.fretColors.enumerated()), id: \.offset) { index, fret in
                    let pressed = guitar.frets.contains(fret.0)
                    let shape = UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 7, topTrailingRadius: 7)
                    shape
                        .fill(pressed ? fret.1 : fret.1.opacity(0.22))
                        .overlay(shape.strokeBorder(pressed ? Color.white : fret.1, lineWidth: pressed ? 2 : 2.5))
                        .frame(width: 18, height: 16)
                        .position(x: 50 + CGFloat(index) * 21, y: 58)
                }

                // Strum bar: runs along the body, on the neck side; one edge is "up", the other "down"
                Capsule().fill(Color(white: 0.02)).overlay(Capsule().stroke(hardware, lineWidth: 1))
                    .frame(width: 42, height: 18).position(x: 219, y: 56)
                // Which half lights for which direction, and which of plus and minus is which below, were
                // corrected by trying them on the real guitar. Don't swap them by reasoning about the turn.
                strumHalf(pressed: guitar.strumUp).position(x: 219, y: 52.8)
                strumHalf(pressed: guitar.strumDown).position(x: 219, y: 59.2)

                // Plus and minus in their figure-eight housing
                Capsule().fill(Color(white: 0.02)).overlay(Capsule().stroke(hardware, lineWidth: 1))
                    .frame(width: 30, height: 16).rotationEffect(.degrees(30)).position(x: 263, y: 62)
                small(guitar.minus, "minus").position(x: 257.5, y: 58.8)
                small(guitar.plus, "plus").position(x: 268.5, y: 65.2)

                // Whammy bar: on the cutaway side of the body, mounted at its tail end. The bar reaches
                // up along the edge and swings in over the body as it is pressed.
                Capsule()
                    .fill(whammyFraction > 0.1 ? Color.accentColor : Color(white: 0.72))
                    .frame(width: 38, height: 3.5)
                    .rotationEffect(.degrees(-10 + 24 * Double(whammyFraction)), anchor: .trailing)
                    .position(x: 243, y: 81.5)
                RoundedRectangle(cornerRadius: 2).fill(hardware).frame(width: 9, height: 7).position(x: 262, y: 81.5)
            }
            .frame(width: 288, height: 116)
            // Drawn lying flat with the headstock on the left, then mirrored (so it is a right-handed
            // guitar) and turned so the neck rises 45 degrees to the left: headstock upper left, body
            // lower right, the way the player sees it.
            .scaleEffect(x: -0.9, y: 0.9)
            .rotationEffect(.degrees(-135))
            .frame(width: 288, height: 236)

            // Star power sits in the corner the tilted guitar leaves empty.
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(tilt ? Color.yellow : Color.secondary.opacity(0.5))
                    Text("Star power").font(.caption).foregroundStyle(.secondary)
                }
                Capsule()
                    .fill(tilt ? Color.accentColor : .clear)
                    .overlay(Capsule().stroke(Color.secondary.opacity(0.6)))
                    .frame(width: 78, height: 7)
                Text("raise the neck").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(.bottom, 2)
        }
        .accessibilityElement()
        .accessibilityLabel("Guitar controls")
    }

    private func strumHalf(pressed: Bool) -> some View {
        Capsule()
            .fill(pressed ? Color.accentColor : Color(white: 0.26))
            .frame(width: 35, height: 5.4)
    }

    private func small(_ pressed: Bool, _ symbol: String) -> some View {
        Circle()
            .fill(pressed ? Color.accentColor : Color(white: 0.24))
            .overlay(Circle().stroke(hardware, lineWidth: 0.75))
            .overlay(Image(systemName: symbol).font(.system(size: 6, weight: .bold))
                .foregroundStyle(pressed ? Color.white : Color(white: 0.75))
                .rotationEffect(.degrees(135)).scaleEffect(x: -1))    // undo the guitar's mirror and turn so the symbol reads upright
            .frame(width: 11, height: 11)
    }
}

/// The Les Paul outline in the view's 288 × 130 space, symmetric about the neck's centre line
/// (y = 58) except for the cutaway. Proportions follow the real guitar: the lower bout is about
/// three quarters as wide as the body is long, the upper bout about half, with a waist between.
struct LesPaulBody: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 178, y: 48))                                                                    // neck joint, upper side
        p.addCurve(to: CGPoint(x: 202, y: 30), control1: CGPoint(x: 178, y: 38), control2: CGPoint(x: 188, y: 30))   // shoulder
        p.addCurve(to: CGPoint(x: 223, y: 35), control1: CGPoint(x: 212, y: 30), control2: CGPoint(x: 216, y: 34))   // waist
        p.addCurve(to: CGPoint(x: 254, y: 18), control1: CGPoint(x: 232, y: 36), control2: CGPoint(x: 240, y: 18))   // lower bout
        p.addCurve(to: CGPoint(x: 286, y: 58), control1: CGPoint(x: 272, y: 18), control2: CGPoint(x: 286, y: 36))
        p.addCurve(to: CGPoint(x: 254, y: 98), control1: CGPoint(x: 286, y: 80), control2: CGPoint(x: 272, y: 98))
        p.addCurve(to: CGPoint(x: 223, y: 81), control1: CGPoint(x: 240, y: 98), control2: CGPoint(x: 232, y: 80))   // waist
        p.addCurve(to: CGPoint(x: 203, y: 87), control1: CGPoint(x: 216, y: 82), control2: CGPoint(x: 211, y: 87))
        p.addCurve(to: CGPoint(x: 185, y: 84), control1: CGPoint(x: 196, y: 87), control2: CGPoint(x: 188, y: 88))   // horn
        p.addCurve(to: CGPoint(x: 190, y: 68), control1: CGPoint(x: 190, y: 80), control2: CGPoint(x: 193, y: 73))   // cutaway
        p.addLine(to: CGPoint(x: 178, y: 68))                                                                 // neck joint, lower side
        p.closeSubpath()
        return p
    }
}

/// The Les Paul headstock: flares wider than the neck and ends in the "open book" notch.
struct Headstock: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 36, y: 48))
        p.addLine(to: CGPoint(x: 27, y: 42))
        p.addLine(to: CGPoint(x: 9, y: 40))
        p.addQuadCurve(to: CGPoint(x: 4, y: 46), control: CGPoint(x: 4, y: 40))
        p.addQuadCurve(to: CGPoint(x: 8, y: 58), control: CGPoint(x: 5, y: 54))     // open-book notch
        p.addQuadCurve(to: CGPoint(x: 4, y: 70), control: CGPoint(x: 5, y: 62))
        p.addQuadCurve(to: CGPoint(x: 9, y: 76), control: CGPoint(x: 4, y: 76))
        p.addLine(to: CGPoint(x: 27, y: 74))
        p.addLine(to: CGPoint(x: 36, y: 68))
        p.closeSubpath()
        return p
    }
}

#Preview("Guitar, chord held, strumming, whammy half") {
    GuitarView(guitar: GuitarState(frets: [.red, .blue], strumUp: false, strumDown: true, plus: false, minus: false, whammy: 21),
               tilt: true).padding()
}

#Preview("Guitar, idle") {
    GuitarView(guitar: .idle, tilt: false).padding()
}
