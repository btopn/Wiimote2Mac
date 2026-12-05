public struct Frets: OptionSet, Sendable, Hashable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let green = Frets(rawValue: 1)
    public static let red = Frets(rawValue: 2)
    public static let yellow = Frets(rawValue: 4)
    public static let blue = Frets(rawValue: 8)
    public static let orange = Frets(rawValue: 16)
}

/// Everything the Guitar Hero guitar reports through the Wiimote's extension port.
public struct GuitarState: Equatable, Sendable {
    public var frets: Frets
    public var strumUp: Bool
    public var strumDown: Bool
    public var plus: Bool
    public var minus: Bool
    /// 0–31. About 15–16 at rest and 26 fully pressed on the guitar this was measured on.
    public var whammy: UInt8

    public init(frets: Frets, strumUp: Bool, strumDown: Bool, plus: Bool, minus: Bool, whammy: UInt8) {
        self.frets = frets
        self.strumUp = strumUp
        self.strumDown = strumDown
        self.plus = plus
        self.minus = minus
        self.whammy = whammy
    }

    public static let idle = GuitarState(frets: [], strumUp: false, strumDown: false, plus: false, minus: false, whammy: 16)

    /// Decodes the first six extension bytes. Buttons are active-low.
    public init?(ext: [UInt8]) {
        guard ext.count >= 6 else { return nil }
        let b4 = ~ext[4], b5 = ~ext[5]
        var frets: Frets = []
        if b5 & 0x10 != 0 { frets.insert(.green) }
        if b5 & 0x40 != 0 { frets.insert(.red) }
        if b5 & 0x08 != 0 { frets.insert(.yellow) }
        if b5 & 0x20 != 0 { frets.insert(.blue) }
        if b5 & 0x80 != 0 { frets.insert(.orange) }
        self.init(frets: frets,
                  strumUp: b5 & 0x01 != 0,
                  strumDown: b4 & 0x40 != 0,
                  plus: b4 & 0x04 != 0,
                  minus: b4 & 0x10 != 0,
                  whammy: ext[3] & 0x1f)
    }
}
