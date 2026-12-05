public enum ExtensionKind: Equatable, Sendable {
    case none, guitar, unsupported
}

/// Drives the Wiimote from "just attached" to "streaming input": turns on an LED, asks for status,
/// unlocks and identifies whatever is in the extension port, and picks a report mode.
/// Pure state machine: feed it input reports, send whatever it returns.
public struct ConnectionSequencer: Sendable {
    public enum Phase: Equatable, Sendable {
        case idle, awaitingStatus, unlocking1, unlocking2, readingID, streaming
    }

    public private(set) var phase: Phase = .idle
    public private(set) var ext: ExtensionKind = .none
    public private(set) var battery: UInt8?

    static let guitarID: [UInt8] = [0x00, 0x00, 0xa4, 0x20, 0x01, 0x03]

    public init() {}

    public mutating func start() -> [[UInt8]] {
        phase = .awaitingStatus
        ext = .none
        return [OutputReport.leds(0x10), OutputReport.statusRequest()]
    }

    public mutating func handle(_ report: InputReport) -> [[UInt8]] {
        switch report {
        case let .status(_, extensionConnected, battery):
            // Arrives on request and also unprompted whenever something is plugged or unplugged.
            // Either way the Wiimote has dropped its report mode, so the handshake starts over.
            self.battery = battery
            ext = .none
            if extensionConnected {
                phase = .unlocking1
                return [OutputReport.writeExtensionRegister(offset: 0xf0, value: 0x55)]
            }
            phase = .streaming
            return [OutputReport.setMode(0x31, continuous: true)]

        case let .ack(report, error):
            guard report == 0x16, phase == .unlocking1 || phase == .unlocking2 else { return [] }
            guard error == 0 else { return restart() }
            if phase == .unlocking1 {
                phase = .unlocking2
                return [OutputReport.writeExtensionRegister(offset: 0xfb, value: 0x00)]
            }
            phase = .readingID
            return [OutputReport.readExtensionID()]

        case let .readData(error, _, data):
            guard phase == .readingID else { return [] }
            guard error == 0 else { return restart() }
            ext = data == Self.guitarID ? .guitar : .unsupported
            phase = .streaming
            return [OutputReport.setMode(0x35, continuous: true)]

        case .data:
            return []
        }
    }

    private mutating func restart() -> [[UInt8]] {
        phase = .awaitingStatus
        return [OutputReport.statusRequest()]
    }
}
