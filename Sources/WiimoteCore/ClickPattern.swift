import Foundation

/// A steady run of clicks, worked out sample by sample from the time, so each click lands exactly
/// on its beat and the timing can be nudged while it plays.
public struct ClickPattern: Sendable {
    public let interval: Double
    /// This many clicks at the start are lower, so it's clear when the ones that count begin.
    public let countIn: Int
    /// nil keeps clicking until stopped.
    public let beats: Int?

    static let length = 0.04

    public init(interval: Double, countIn: Int, beats: Int?) {
        self.interval = interval
        self.countIn = countIn
        self.beats = beats
    }

    /// The sound at `time` seconds after the first beat, from -1 to 1.
    public func sample(at time: Double) -> Float {
        guard time >= 0 else { return 0 }
        let beat = Int(time / interval)
        if let beats, beat >= beats { return 0 }
        let t = time - Double(beat) * interval
        guard t < Self.length else { return 0 }
        let pitch = beat < countIn ? 1100.0 : 1760.0
        return Float(sin(2 * .pi * pitch * t) * exp(-t / 0.008) * 0.8)
    }
}
