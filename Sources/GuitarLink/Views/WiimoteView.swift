import SwiftUI
import WiimoteCore

/// A drawing of a Wiimote, laid out like the real one: power, d-pad, A, minus/home/plus, speaker,
/// 1, 2 and the player lights. Buttons turn the accent colour while they are held.
struct WiimoteView: View {
    let buttons: CoreButtons

    private let shell = Color(white: 0.96)
    private let shellEdge = Color(white: 0.62)
    private let key = Color(white: 0.90)
    private let ink = Color(white: 0.35)

    var body: some View {
        ZStack {
            // Shell
            RoundedRectangle(cornerRadius: 13)
                .fill(shell)
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(shellEdge, lineWidth: 1.5))
                .frame(width: 66, height: 238)
                .position(x: 144, y: 125)

            // Power
            Circle().fill(Color(red: 0.82, green: 0.27, blue: 0.24)).frame(width: 7, height: 7).position(x: 123, y: 20)

            // D-pad
            dpadArm(.up, width: 13, height: 15).position(x: 144, y: 36)
            dpadArm(.down, width: 13, height: 15).position(x: 144, y: 62)
            dpadArm(.left, width: 15, height: 13).position(x: 131, y: 49)
            dpadArm(.right, width: 15, height: 13).position(x: 157, y: 49)
            Rectangle().fill(key).frame(width: 13, height: 13).position(x: 144, y: 49)

            // A
            round(.a, diameter: 30) { Text("A").font(.system(size: 13, weight: .semibold)) }.position(x: 144, y: 97)

            // Minus, home, plus
            round(.minus, diameter: 13) { Image(systemName: "minus").font(.system(size: 7, weight: .bold)) }.position(x: 124, y: 138)
            round(.home, diameter: 13) { Image(systemName: "house.fill").font(.system(size: 6)) }.position(x: 144, y: 138)
            round(.plus, diameter: 13) { Image(systemName: "plus").font(.system(size: 7, weight: .bold)) }.position(x: 164, y: 138)

            // Speaker grille
            ForEach(0..<5, id: \.self) { row in
                ForEach(0..<4, id: \.self) { column in
                    Circle().fill(shellEdge)
                        .frame(width: 2.5, height: 2.5)
                        .position(x: 135 + CGFloat(column) * 6, y: 155 + CGFloat(row) * 5)
                }
            }

            // 1 and 2
            round(.one, diameter: 19) { Text("1").font(.system(size: 10, weight: .semibold)) }.position(x: 144, y: 194)
            round(.two, diameter: 19) { Text("2").font(.system(size: 10, weight: .semibold)) }.position(x: 144, y: 217)

            // Player lights: the first is on while connected
            ForEach(0..<4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1)
                    .fill(i == 0 ? Color(red: 0.25, green: 0.55, blue: 1.0) : Color(white: 0.82))
                    .frame(width: 7, height: 4)
                    .position(x: 127.5 + CGFloat(i) * 11, y: 235)
            }

            // B is the trigger on the back, so it's shown beside the body
            VStack(spacing: 3) {
                UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 12, bottomTrailingRadius: 12, topTrailingRadius: 5)
                    .fill(buttons.contains(.b) ? Color.accentColor : key)
                    .overlay(UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 12, bottomTrailingRadius: 12, topTrailingRadius: 5)
                        .stroke(shellEdge))
                    .overlay(Text("B").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(buttons.contains(.b) ? Color.white : ink))
                    .frame(width: 34, height: 44)
                Text("trigger on back").font(.caption2).foregroundStyle(.secondary)
            }
            .position(x: 232, y: 100)
        }
        .frame(width: 288, height: 250)
        .scaleEffect(0.88)
        .frame(width: 288, height: 220)
        .accessibilityElement()
        .accessibilityLabel("Wiimote buttons")
    }

    private func dpadArm(_ button: CoreButtons, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(buttons.contains(button) ? Color.accentColor : key)
            .overlay(RoundedRectangle(cornerRadius: 2).stroke(shellEdge, lineWidth: 0.75))
            .frame(width: width, height: height)
    }

    private func round<Label: View>(_ button: CoreButtons, diameter: CGFloat, @ViewBuilder label: () -> Label) -> some View {
        let pressed = buttons.contains(button)
        return Circle()
            .fill(pressed ? Color.accentColor : key)
            .overlay(Circle().stroke(shellEdge))
            .overlay(label().foregroundStyle(pressed ? Color.white : ink))
            .frame(width: diameter, height: diameter)
    }
}

#Preview("Wiimote, A and left held") {
    WiimoteView(buttons: [.a, .left, .b]).padding()
}

#Preview("Wiimote, idle") {
    WiimoteView(buttons: []).padding()
}
