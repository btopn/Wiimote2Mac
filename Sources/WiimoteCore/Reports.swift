/// The Wiimote's own buttons. Raw value packs the two button bytes that lead every input report.
public struct CoreButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt16
    public init(rawValue: UInt16) { self.rawValue = rawValue }
    public init(byte1: UInt8, byte2: UInt8) {
        rawValue = UInt16(byte1 & 0x1f) | UInt16(byte2 & 0x9f) << 8
    }

    public static let left = CoreButtons(rawValue: 0x0001)
    public static let right = CoreButtons(rawValue: 0x0002)
    public static let down = CoreButtons(rawValue: 0x0004)
    public static let up = CoreButtons(rawValue: 0x0008)
    public static let plus = CoreButtons(rawValue: 0x0010)
    public static let two = CoreButtons(rawValue: 0x0100)
    public static let one = CoreButtons(rawValue: 0x0200)
    public static let b = CoreButtons(rawValue: 0x0400)
    public static let a = CoreButtons(rawValue: 0x0800)
    public static let minus = CoreButtons(rawValue: 0x1000)
    public static let home = CoreButtons(rawValue: 0x8000)
}

public struct Accel: Equatable, Sendable {
    public let x, y, z: UInt8
    public init(x: UInt8, y: UInt8, z: UInt8) { self.x = x; self.y = y; self.z = z }
}

/// Builders for reports sent to the Wiimote. Each starts with the HID report ID.
public enum OutputReport {
    public static func leds(_ mask: UInt8) -> [UInt8] { [0x11, mask] }

    public static func statusRequest() -> [UInt8] { [0x15, 0x00] }

    /// Writes one byte to the extension controller's register block at 0xA400xx.
    public static func writeExtensionRegister(offset: UInt8, value: UInt8) -> [UInt8] {
        [0x16, 0x04, 0xa4, 0x00, offset, 0x01, value] + [UInt8](repeating: 0, count: 15)
    }

    /// Reads the 6-byte extension identifier at 0xA400FA.
    public static func readExtensionID() -> [UInt8] { [0x17, 0x04, 0xa4, 0x00, 0xfa, 0x00, 0x06] }

    public static func setMode(_ mode: UInt8, continuous: Bool) -> [UInt8] {
        [0x12, continuous ? 0x04 : 0x00, mode]
    }
}

public enum InputReport: Equatable, Sendable {
    case status(buttons: CoreButtons, extensionConnected: Bool, battery: UInt8)
    case readData(error: UInt8, offset: UInt16, data: [UInt8])
    case ack(report: UInt8, error: UInt8)
    case data(buttons: CoreButtons, accel: Accel?, ext: [UInt8])

    /// Decodes one input report whose first byte is the report ID. Returns nil for anything
    /// truncated or unrecognised, so callers can ignore it.
    public static func parse(_ bytes: [UInt8]) -> InputReport? {
        guard bytes.count >= 3 else { return nil }
        let buttons = CoreButtons(byte1: bytes[1], byte2: bytes[2])
        func accel() -> Accel { Accel(x: bytes[3], y: bytes[4], z: bytes[5]) }

        switch bytes[0] {
        case 0x20:
            guard bytes.count >= 7 else { return nil }
            return .status(buttons: buttons, extensionConnected: bytes[3] & 0x02 != 0, battery: bytes[6])
        case 0x21:
            guard bytes.count >= 6 else { return nil }
            let size = Int(bytes[3] >> 4) + 1
            guard bytes.count >= 6 + size else { return nil }
            return .readData(error: bytes[3] & 0x0f,
                             offset: UInt16(bytes[4]) << 8 | UInt16(bytes[5]),
                             data: Array(bytes[6..<(6 + size)]))
        case 0x22:
            guard bytes.count >= 5 else { return nil }
            return .ack(report: bytes[3], error: bytes[4])
        case 0x30:
            return .data(buttons: buttons, accel: nil, ext: [])
        case 0x31:
            guard bytes.count >= 6 else { return nil }
            return .data(buttons: buttons, accel: accel(), ext: [])
        case 0x32:
            guard bytes.count >= 11 else { return nil }
            return .data(buttons: buttons, accel: nil, ext: Array(bytes[3..<11]))
        case 0x35:
            guard bytes.count >= 22 else { return nil }
            return .data(buttons: buttons, accel: accel(), ext: Array(bytes[6..<22]))
        default:
            return nil
        }
    }
}
