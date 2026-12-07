import Darwin

/// The Mac's monotonic clock in seconds: the same clock Core Audio uses for its host times, so a
/// strum's arrival time and a click's play time can be compared directly.
public enum HostClock {
    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    public static func now() -> Double { seconds(fromHostTime: mach_absolute_time()) }

    public static func seconds(fromHostTime ticks: UInt64) -> Double {
        Double(ticks) * Double(timebase.numer) / Double(timebase.denom) / 1_000_000_000
    }

    public static func hostTime(fromSeconds seconds: Double) -> UInt64 {
        UInt64(seconds * 1_000_000_000 * Double(timebase.denom) / Double(timebase.numer))
    }
}
