import SwiftUI
import WiimoteCore

struct KeyBindingsView: View {
    let onDone: () -> Void

    private static let names: [UInt16: String] = [
        0: "A", 1: "S", 38: "J", 40: "K", 37: "L", 126: "↑", 125: "↓", 36: "Return", 4: "H", 49: "Space", 41: ";",
    ]

    private var rows: [(String, UInt16)] {
        let b = KeyBindings.standard
        return [("Green", b.green), ("Red", b.red), ("Yellow", b.yellow), ("Blue", b.blue), ("Orange", b.orange),
                ("Strum up", b.strumUp), ("Strum down", b.strumDown), ("Plus (start)", b.plus),
                ("Minus", b.minus), ("Whammy", b.whammy), ("Raise the neck", b.tilt)]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Key bindings").font(.headline)
                Spacer()
                Button("Done", action: onDone).buttonStyle(PillButtonStyle(prominent: false))
            }
            Text("These are Clone Hero's default keyboard controls, so there's nothing to set up. If you've changed them in Clone Hero, reset its keyboard controls in Settings → Controls.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 3) {
                ForEach(rows, id: \.0) { name, code in
                    HStack {
                        Text(name)
                        Spacer()
                        Text(Self.names[code] ?? "Key \(code)")
                            .font(.system(.body, design: .monospaced))
                            .padding(.horizontal, 6)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .font(.callout)
                }
            }
        }
    }
}

#Preview { KeyBindingsView {}.padding().frame(width: 320) }
