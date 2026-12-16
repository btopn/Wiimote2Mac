import Foundation

/// Clone Hero's two timing offsets, in milliseconds.
public struct Offsets: Codable, Equatable, Sendable {
    public var audio: Int
    public var video: Int
    public init(audio: Int, video: Int) { self.audio = audio; self.video = video }
}

/// Clone Hero has one pair of offsets, but every speaker and headphone has its own delay (built-in
/// speakers about 20 ms, Bluetooth headphones well over 100). This keeps a pair for each output and
/// decides what to do when the output in use isn't the one Clone Hero is set up for.
public struct OffsetProfiles: Codable, Equatable, Sendable {
    public struct Profile: Codable, Equatable, Sendable {
        public var name: String
        public var offsets: Offsets
        public init(name: String, offsets: Offsets) { self.name = name; self.offsets = offsets }
    }

    public enum Advice: Equatable, Sendable {
        case none
        /// Clone Hero holds another output's offsets. `safe` means they are ones this app saved, so
        /// replacing them loses nothing; otherwise the person set them and should be asked.
        case switchTo(Offsets, safe: Bool)
        /// Other outputs have been calibrated, but not this one.
        case notCalibrated
    }

    /// By the output's system identifier.
    public private(set) var byOutput: [String: Profile] = [:]

    public init() {}

    public mutating func save(_ offsets: Offsets, output: String, name: String) {
        byOutput[output] = Profile(name: name, offsets: offsets)
    }

    public func advice(current: Offsets?, output: String) -> Advice {
        guard let current, !byOutput.isEmpty else { return .none }
        guard let wanted = byOutput[output]?.offsets else { return .notCalibrated }
        if wanted == current { return .none }
        return .switchTo(wanted, safe: byOutput.values.contains { $0.offsets == current })
    }

    /// Clone Hero has just closed, having been used on `output` throughout. Offsets that match
    /// nothing saved were changed inside the game, so they become this output's offsets.
    public mutating func adopt(current: Offsets?, output: String) {
        guard let current, byOutput[output] != nil,
              !byOutput.values.contains(where: { $0.offsets == current }) else { return }
        byOutput[output]?.offsets = current
    }
}
