import Foundation

/// How far behind a cue the person's strums landed, measured over one calibration run.
public struct CalibrationMeasurement: Equatable, Sendable {
    /// Average delay from the cue to the strum arriving, in milliseconds. Positive means late.
    public let lagMs: Double
    /// Standard deviation of the strums that counted, in milliseconds. Small means steady rhythm.
    public let spreadMs: Double
    /// How many beats got a strum that counted.
    public let hits: Int
    /// How many beats there were.
    public let beats: Int

    public init(lagMs: Double, spreadMs: Double, hits: Int, beats: Int) {
        self.lagMs = lagMs
        self.spreadMs = spreadMs
        self.hits = hits
        self.beats = beats
    }

    /// Steady enough to trust. Strums scattered further than this are mostly guessing.
    public var isSteady: Bool { spreadMs <= 30 }
}

public enum Calibration {
    /// The fewest strums a run needs before its average means anything.
    public static let minimumHits = 8

    /// Pairs each beat with the strum nearest to it and averages how late the strums were.
    ///
    /// A strum only counts for a beat if it lands within 40% of the beat interval either side, so
    /// count-in strums and double strums are ignored. Strums far from the rest (a Bluetooth stall,
    /// a slip of the hand) are dropped before averaging. Returns nil if too few strums count.
    ///
    /// - Parameters:
    ///   - beats: when each cue happened, in seconds, ascending.
    ///   - strums: when each strum arrived, in seconds, on the same clock.
    public static func measure(beats: [Double], strums: [Double]) -> CalibrationMeasurement? {
        guard beats.count >= 2 else { return nil }
        let interval = (beats.last! - beats.first!) / Double(beats.count - 1)
        let window = interval * 0.4
        let sorted = strums.sorted()

        var used = Set<Int>()
        var deltas: [Double] = []
        for beat in beats {
            var best: (index: Int, delta: Double)?
            for (index, strum) in sorted.enumerated() where !used.contains(index) {
                let delta = strum - beat
                guard abs(delta) <= window else { continue }
                if best == nil || abs(delta) < abs(best!.delta) { best = (index, delta) }
            }
            if let best {
                used.insert(best.index)
                deltas.append(best.delta)
            }
        }
        guard deltas.count >= minimumHits else { return nil }

        // Drop outliers: anything further from the median than three robust standard deviations,
        // but never tighter than 25 ms, so an unusually steady player keeps all their strums.
        let median = Self.median(deltas)
        let mad = Self.median(deltas.map { abs($0 - median) }) * 1.4826
        let limit = max(0.025, 3 * mad)
        let kept = deltas.filter { abs($0 - median) <= limit }
        guard kept.count >= minimumHits else { return nil }

        let mean = kept.reduce(0, +) / Double(kept.count)
        let variance = kept.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(kept.count)
        return CalibrationMeasurement(lagMs: mean * 1000, spreadMs: variance.squareRoot() * 1000,
                                      hits: kept.count, beats: beats.count)
    }

    /// Turns the two measurements into Clone Hero's two offsets.
    ///
    /// - Clone Hero's **video offset** moves the hit window to make up for the screen and the
    ///   guitar being late. That is exactly the visual measurement: how late strums land after a
    ///   note visibly crosses the line.
    /// - Its **audio offset** moves the audio relative to the notes. The audio measurement is
    ///   sound lag plus the same guitar lag, so the guitar lag (already covered by the video offset)
    ///   is taken back out by subtracting the visual measurement.
    public static func cloneHeroOffsets(audioLagMs: Double, videoLagMs: Double) -> (audio: Int, video: Int) {
        (audio: Int((audioLagMs - videoLagMs).rounded()), video: Int(videoLagMs.rounded()))
    }

    private static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}

/// Reads and rewrites the `[offsets]` section of Clone Hero's settings.ini, leaving every other
/// line exactly as it was.
public enum CloneHeroINI {
    public static func offsets(in text: String) -> (audio: Int, video: Int)? {
        var inOffsets = false
        var audio: Int?, video: Int?
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.hasPrefix("[") { inOffsets = line.lowercased() == "[offsets]"; continue }
            guard inOffsets, let (key, value) = keyValue(line) else { continue }
            if key == "audio" { audio = Int(value) }
            if key == "video" { video = Int(value) }
        }
        guard let audio, let video else { return nil }
        return (audio, video)
    }

    public static func setting(audio: Int, video: Int, in text: String) -> String {
        let newline = text.contains("\r\n") ? "\r\n" : "\n"
        var lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        let wanted = ["video": "\(video)", "audio": "\(audio)"]

        guard let header = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces).lowercased() == "[offsets]" }) else {
            if lines.last == "" { lines.removeLast() }
            lines += ["", "[offsets]", "video = \(video)", "audio = \(audio)", ""]
            return lines.joined(separator: newline)
        }
        var end = header + 1
        while end < lines.count, !lines[end].trimmingCharacters(in: .whitespaces).hasPrefix("[") { end += 1 }

        var missing = wanted
        for i in (header + 1)..<end {
            guard let (key, _) = keyValue(lines[i]), let value = wanted[key] else { continue }
            lines[i] = "\(key) = \(value)"
            missing[key] = nil
        }
        for key in ["video", "audio"] where missing[key] != nil {
            lines.insert("\(key) = \(missing[key]!)", at: header + 1)
        }
        return lines.joined(separator: newline)
    }

    private static func keyValue(_ line: String) -> (String, String)? {
        guard let eq = line.firstIndex(of: "=") else { return nil }
        let key = line[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
        let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespacesAndNewlines)
        return (key, value)
    }
}
