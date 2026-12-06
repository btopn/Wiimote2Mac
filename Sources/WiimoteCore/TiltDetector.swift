/// Decides whether the guitar neck is raised (star power) from the Wiimote's accelerometer.
///
/// A fixed threshold doesn't work: the resting value differs a lot between people and postures.
/// So the detector keeps a slow-moving picture of the normal position and reports a tilt when the
/// axis moves a set distance away from it. Starting position counts as normal, a slow change of
/// posture is followed without firing, and a raise that is held becomes the new normal after a few
/// seconds. Jolts from strumming are smoothed out.
///
/// Measured on a Wii Guitar Hero guitar (Fixtures/guitar.txt): raising the neck drops the Y axis
/// by roughly 15–20 counts from wherever it sits in playing position, and that resting value
/// differs a lot between people and postures (about 96 to 120 seen). So: on at 10 counts below
/// normal, off within 5. At ~90 reports a second, smoothing 0.1 is about a tenth of a second and
/// a baseline rate of 0.002 follows posture changes over several seconds.
public struct TiltDetector: Sendable {
    static let onDelta = 10.0
    static let offDelta = 5.0
    /// Weight of each new sample in the smoothed value.
    static let smoothing = 0.1
    /// How fast "normal" follows the smoothed value, per sample.
    static let baselineRate = 0.002

    private var filtered: Double?
    private var baseline: Double?
    private var tilted = false

    public init() {}

    public mutating func update(_ accel: Accel) -> Bool {
        let raw = Double(accel.y)
        let value = filtered.map { $0 + (raw - $0) * Self.smoothing } ?? raw
        filtered = value
        let normal = baseline.map { $0 + (value - $0) * Self.baselineRate } ?? value
        baseline = normal

        let drop = normal - value       // the Y axis falls as the neck rises
        if drop >= Self.onDelta {
            tilted = true
        } else if drop <= Self.offDelta {
            tilted = false
        }
        return tilted
    }
}
