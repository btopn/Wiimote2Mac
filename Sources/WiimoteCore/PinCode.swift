/// The PIN a Wiimote expects when paired with its red sync button: the host's Bluetooth address, reversed.
public enum PinCode {
    /// Parses "a4-83-e7-12-34-56" or "A4:83:E7:12:34:56" and returns the six bytes in reverse order.
    public static func syncPin(hostAddress: String) -> [UInt8]? {
        let parts = hostAddress.split(omittingEmptySubsequences: false) { $0 == "-" || $0 == ":" }
        guard parts.count == 6 else { return nil }
        var bytes: [UInt8] = []
        for part in parts {
            guard part.count == 2, let byte = UInt8(part, radix: 16) else { return nil }
            bytes.append(byte)
        }
        return bytes.reversed()
    }

    /// macOS carries a legacy PIN internally as an integer with the first byte lowest.
    public static func packed(_ bytes: [UInt8]) -> Int64 {
        bytes.prefix(8).enumerated().reduce(Int64(0)) { $0 | Int64($1.element) << (8 * Int64($1.offset)) }
    }

    /// A PIN containing a zero byte can't survive that integer (or any C-string step after it).
    public static func isDeliverable(_ bytes: [UInt8]) -> Bool {
        bytes.count == 6 && !bytes.contains(0)
    }
}
