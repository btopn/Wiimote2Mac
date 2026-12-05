// Measures how evenly a connected Wiimote's input reports arrive. Listens only: it sends nothing to
// the Wiimote, so it can run alongside Wiimote2Mac. Usage: StallProbe [seconds]
//
// A healthy link delivers about 90 reports a second. Two things show up here:
//   - about 27 a second: a Bluetooth scan is running somewhere (see docs/HOW-IT-WORKS.md)
//   - a stall of 35-50 ms about three times a second: macOS's own background Bluetooth LE scan
import Foundation
import IOKit.hid

setvbuf(stdout, nil, _IOLBF, 0)
let seconds = CommandLine.arguments.count > 1 ? Double(CommandLine.arguments[1]) ?? 30 : 30
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
func nowMs() -> Double { Double(mach_absolute_time()) * Double(timebase.numer) / Double(timebase.denom) / 1e6 }

var stamps: [Double] = []
var attached = false

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x057e] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, _ in
    guard !attached else { return }
    attached = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { stamps.removeAll() }      // skip the first second
    DispatchQueue.main.asyncAfter(deadline: .now() + 1 + seconds) { report(); exit(0) }
}, nil)
IOHIDManagerRegisterInputReportCallback(manager, { _, _, _, _, _, report, _ in
    if report[0] >= 0x30 { stamps.append(nowMs()) }     // data reports only
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))

func report() {
    guard stamps.count > 2 else { print("no reports received"); return }
    let gaps = zip(stamps, stamps.dropFirst()).map { $1 - $0 }
    let sorted = gaps.sorted()
    func percentile(_ p: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))] }
    let duration = (stamps.last! - stamps.first!) / 1000
    func perSecond(_ threshold: Double) -> Double { Double(gaps.filter { $0 > threshold }.count) / duration }
    print(String(format: "reports: %.1f per second over %.0f s", Double(stamps.count) / duration, duration))
    print(String(format: "gap between reports: median %.1f ms, 99th percentile %.1f ms, longest %.1f ms",
                 percentile(0.5), percentile(0.99), sorted.last!))
    print(String(format: "stalls: over 30 ms %.2f/s, over 40 ms %.2f/s, over 60 ms %.2f/s",
                 perSecond(30), perSecond(40), perSecond(60)))
}

DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
    if !attached { print("No Wiimote connected. Pair it with Wiimote2Mac first."); exit(1) }
}
RunLoop.main.run()
