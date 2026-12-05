import SwiftUI

/// The app icon, drawn at 1024 × 1024: the black Les Paul on a green tile, lying on a diagonal
/// with its five fret buttons lit. `GuitarLink -RenderIcon <file.png>` writes it out;
/// scripts/make-icon.sh turns that into Resources/AppIcon.icns.
struct AppIconView: View {
    private static let fretColors: [Color] = [
        Color(red: 0.10, green: 0.75, blue: 0.52), Color(red: 0.90, green: 0.18, blue: 0.24),
        Color(red: 0.99, green: 0.84, blue: 0.12), Color(red: 0.16, green: 0.42, blue: 0.96),
        Color(red: 0.99, green: 0.46, blue: 0.12),
    ]

    var body: some View {
        let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            tile.fill(LinearGradient(colors: [Color(red: 0.24, green: 0.80, blue: 0.44), Color(red: 0.08, green: 0.52, blue: 0.30)],
                                     startPoint: .top, endPoint: .bottom))
            guitar
                .frame(width: 288, height: 116)
                .scaleEffect(x: -3.3, y: 3.3)      // mirrored: body lower left, headstock upper right
                .rotationEffect(.degrees(-40))
                .offset(x: 14, y: 2)
                .shadow(color: .black.opacity(0.35), radius: 18, x: 0, y: 14)
        }
        .frame(width: 824, height: 824)
        .clipShape(tile)
        .frame(width: 1024, height: 1024)
    }

    /// The guitar in the same 288-wide space the panel's drawing uses, pared down so it stays
    /// clean at small sizes: body with binding, strum bar, neck, frets and headstock.
    private var guitar: some View {
        let gloss = Color(white: 0.07)
        return ZStack {
            Rectangle().fill(gloss).frame(width: 150, height: 20).position(x: 109, y: 58)
            Headstock().fill(gloss)
            LesPaulBody().fill(gloss)
            LesPaulBody().stroke(Color.white, lineWidth: 3.6).clipShape(LesPaulBody())
            Rectangle().fill(gloss).frame(width: 8, height: 17).position(x: 180, y: 58)      // no binding across the neck joint

            ForEach(Array(Self.fretColors.enumerated()), id: \.offset) { index, color in
                UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 2, bottomTrailingRadius: 7, topTrailingRadius: 7)
                    .fill(color)
                    .frame(width: 18, height: 15)
                    .position(x: 50 + CGFloat(index) * 21, y: 58)
            }

            Capsule().fill(Color(white: 0.24)).frame(width: 44, height: 10).position(x: 238, y: 58)
        }
    }
}

#Preview("App icon") {
    AppIconView().scaleEffect(0.25).frame(width: 256, height: 256)
}
