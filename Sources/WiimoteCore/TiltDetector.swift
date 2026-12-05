/// Decides whether the guitar neck is raised (star power) from the Wiimote's accelerometer.
/// Watches one axis and smooths out jolts from strumming.
///
/// Two ways of deciding:
/// - **Fixed thresholds**: raised means the axis is past a set value. Simple, but wrong for anyone
///   whose normal playing position already reads past it.
/// - **Relative to how the guitar is held** (what `guitar` uses): the detector keeps a slow-moving
///   picture of the normal position and reports a tilt when the axis moves a set distance away from
///   it. Starting position counts as normal, a slow change of posture is followed without firing,
///   and a raise that is held becomes the new normal after a few seconds.
public struct TiltDetector: Sendable {
    public enum Axis: Sendable { case x, y, z }

    private enum Rule: Sendable {
        case fixed(on: Double, off: Double)
        case relative(raisedIsLower: Bool, onDelta: Double, offDelta: Double, baselineRate: Double)
    }

    private let axis: Axis
    private let rule: Rule
    private let smoothing: Double
    private var filtered: Double?
    private var baseline: Double?
    private var tilted = false

    /// Fixed thresholds. If on > off, tilt turns on at `value >= on` and off at `value <= off`.
    /// If on < off the axis falls as the neck rises and the comparisons are inverted.
    /// `smoothing` is the weight of each new sample, 0 < smoothing <= 1; 1 disables smoothing.
    public init(axis: Axis, onThreshold: UInt8, offThreshold: UInt8, smoothing: Double = 1) {
        self.axis = axis
        self.rule = .fixed(on: Double(onThreshold), off: Double(offThreshold))
        self.smoothing = smoothing
    }

    /// Relative to the normal position. Tilt turns on when the smoothed axis is `onDelta` counts
    /// away from normal (in the raised direction) and off when it is back within `offDelta`.
    /// `baselineRate` is how fast "normal" follows the axis, per sample.
    public init(axis: Axis, raisedIsLower: Bool, onDelta: Double, offDelta: Double,
                smoothing: Double, baselineRate: Double) {
        self.axis = axis
        self.rule = .relative(raisedIsLower: raisedIsLower, onDelta: onDelta, offDelta: offDelta, baselineRate: baselineRate)
        self.smoothing = smoothing
    }

    /// Measured on a Wii Guitar Hero guitar (Fixtures/guitar.txt): raising the neck drops the Y axis
    /// by roughly 15–20 counts from wherever it sits in playing position, and that resting value
    /// differs a lot between people and postures (about 96 to 120 seen). So: on at 10 counts below
    /// normal, off within 5. At ~90 reports a second, smoothing 0.1 is about a tenth of a second and
    /// a baseline rate of 0.002 follows posture changes over several seconds.
    public static let guitar = TiltDetector(axis: .y, raisedIsLower: true, onDelta: 10, offDelta: 5,
                                            smoothing: 0.1, baselineRate: 0.002)

    public mutating func update(_ accel: Accel) -> Bool {
        let raw: Double
        switch axis {
        case .x: raw = Double(accel.x)
        case .y: raw = Double(accel.y)
        case .z: raw = Double(accel.z)
        }
        let value = filtered.map { $0 + (raw - $0) * smoothing } ?? raw
        filtered = value

        switch rule {
        case let .fixed(on, off):
            let rising = on > off
            if rising ? value >= on : value <= on {
                tilted = true
            } else if rising ? value <= off : value >= off {
                tilted = false
            }
        case let .relative(raisedIsLower, onDelta, offDelta, baselineRate):
            let normal = baseline.map { $0 + (value - $0) * baselineRate } ?? value
            baseline = normal
            let delta = raisedIsLower ? normal - value : value - normal
            if delta >= onDelta {
                tilted = true
            } else if delta <= offDelta {
                tilted = false
            }
        }
        return tilted
    }
}
