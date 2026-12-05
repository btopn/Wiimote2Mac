/// One key going down or up, identified by its macOS virtual key code.
public struct KeyEvent: Equatable, Sendable {
    public let keyCode: UInt16
    public let down: Bool
    public init(keyCode: UInt16, down: Bool) { self.keyCode = keyCode; self.down = down }
}

/// Which key each guitar control presses. Values are macOS virtual key codes.
public struct KeyBindings: Equatable, Sendable {
    public var green, red, yellow, blue, orange: UInt16
    public var strumUp, strumDown, plus, minus, whammy, tilt: UInt16

    /// Clone Hero's default keyboard controls, so the game needs no setup: frets A S J K L,
    /// strum on the up/down arrows, Return to start, H and Space for star power, semicolon for whammy.
    /// (Arrow keys are safe only because `CGEventKeyOutput` strips modifier flags; with the Fn flag
    /// left on, macOS mistook them for the dictation shortcut.)
    public static let standard = KeyBindings(green: 0, red: 1, yellow: 38, blue: 40, orange: 37,
                                             strumUp: 126, strumDown: 125, plus: 36, minus: 4,
                                             whammy: 41, tilt: 49)
}

public struct ControllerSnapshot: Equatable, Sendable {
    public var guitar: GuitarState
    public var tilt: Bool
    public init(guitar: GuitarState, tilt: Bool) { self.guitar = guitar; self.tilt = tilt }
}

/// Turns successive controller snapshots into the key-down and key-up events that changed.
public struct KeyMapper: Sendable {
    /// The whammy bar is analog; it counts as pressed from `whammyOn` up and released at `whammyOff` down.
    static let whammyOn: UInt8 = 20
    static let whammyOff: UInt8 = 18

    private let bindings: KeyBindings
    private var held: [UInt16] = []      // in press order
    private var whammyHeld = false

    public init(bindings: KeyBindings = .standard) { self.bindings = bindings }

    /// Pass nil when there is no guitar; every held key is released.
    /// Releases are returned before presses.
    public mutating func update(_ snapshot: ControllerSnapshot?) -> [KeyEvent] {
        let wanted = snapshot.map { desiredKeys($0) } ?? []
        if snapshot == nil { whammyHeld = false }

        let releases = held.filter { !wanted.contains($0) }
        let presses = wanted.filter { !held.contains($0) }
        held = held.filter { wanted.contains($0) } + presses
        return releases.map { KeyEvent(keyCode: $0, down: false) } + presses.map { KeyEvent(keyCode: $0, down: true) }
    }

    private mutating func desiredKeys(_ s: ControllerSnapshot) -> [UInt16] {
        let g = s.guitar
        if g.whammy >= Self.whammyOn { whammyHeld = true } else if g.whammy <= Self.whammyOff { whammyHeld = false }

        let controls: [(Bool, UInt16)] = [
            (g.frets.contains(.green), bindings.green), (g.frets.contains(.red), bindings.red),
            (g.frets.contains(.yellow), bindings.yellow), (g.frets.contains(.blue), bindings.blue),
            (g.frets.contains(.orange), bindings.orange),
            (g.strumUp, bindings.strumUp), (g.strumDown, bindings.strumDown),
            (g.plus, bindings.plus), (g.minus, bindings.minus),
            (whammyHeld, bindings.whammy), (s.tilt, bindings.tilt),
        ]
        var keys: [UInt16] = []
        for (active, key) in controls where active && !keys.contains(key) { keys.append(key) }
        return keys
    }
}
