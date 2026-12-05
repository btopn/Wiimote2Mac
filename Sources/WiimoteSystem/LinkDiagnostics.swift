import Foundation
import IOBluetooth

/// Read-only look at the Bluetooth link to a paired Wiimote, through undocumented IOBluetooth getters.
/// Used to investigate input stalls; nothing here changes the link.
public enum LinkDiagnostics {
    public static func describe() -> String {
        var lines: [String] = []
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        let wiimotes = devices.filter { Pairing.isWiimote(name: $0.name, classOfDevice: $0.classOfDevice) }
        lines.append("paired devices: \(devices.count), wiimotes: \(wiimotes.count)")
        for device in wiimotes {
            lines.append("wiimote connected=\(device.isConnected()) handle=\(device.connectionHandle) rssi=\(device.rawRSSI())")
            for key in ["connectionMode", "connectionModeInterval", "HIDQoSLatency", "HIDSSRHostMaxLatency", "highPriority", "midPriority"] {
                let value = device.responds(to: NSSelectorFromString(key)) ? String(describing: device.value(forKey: key) ?? "nil") : "unsupported"
                lines.append("  \(key) = \(value)")
            }
        }
        if let controller = IOBluetoothHostController.default() {
            for name in ["BluetoothHCIExitSniffMode:outModeChangeResults:", "BluetoothHCIWriteLinkPolicySettings:inLinkPolicySettings:",
                         "BluetoothHCIReadLinkPolicySettings:outLinkPolicySettings:", "BluetoothHCIChangeConnectionPriority:option:"] {
                lines.append("controller responds to \(name): \(controller.responds(to: NSSelectorFromString(name)))")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Reads the link policy for an HCI connection handle and, if asked, tells the controller to leave
    /// sniff (power-saving) mode on that one connection. Standard HCI commands, reached through
    /// undocumented IOBluetooth methods. For measurement only.
    public static func sniffReport(handle: UInt16, exitSniff: Bool, forbidSniff: Bool) -> String {
        guard let controller = IOBluetoothHostController.default() else { return "no host controller" }
        var lines: [String] = ["handle 0x\(String(handle, radix: 16))"]

        typealias ReadPolicy = @convention(c) (AnyObject, Selector, UInt16, UnsafeMutablePointer<UInt16>) -> Int32
        typealias WritePolicy = @convention(c) (AnyObject, Selector, UInt16, UInt16) -> Int32
        typealias ExitSniff = @convention(c) (AnyObject, Selector, UInt16, UnsafeMutablePointer<BluetoothHCIEventModeChangeResults>) -> Int32

        func implementation<T>(_ name: String, as type: T.Type) -> (T, Selector)? {
            let selector = NSSelectorFromString(name)
            guard let method = class_getInstanceMethod(Swift.type(of: controller), selector) else { return nil }
            return (unsafeBitCast(method_getImplementation(method), to: T.self), selector)
        }

        var policy: UInt16 = 0xffff
        if let (read, selector) = implementation("BluetoothHCIReadLinkPolicySettings:outLinkPolicySettings:", as: ReadPolicy.self) {
            let result = read(controller, selector, handle, &policy)
            lines.append("read link policy: result \(String(format: "0x%08x", result)) policy 0x\(String(policy, radix: 16)) (bit 2 = sniff allowed)")
        }
        if forbidSniff, policy != 0xffff,
           let (write, selector) = implementation("BluetoothHCIWriteLinkPolicySettings:inLinkPolicySettings:", as: WritePolicy.self) {
            let result = write(controller, selector, handle, policy & ~0x0004)
            lines.append("write link policy without sniff: result \(String(format: "0x%08x", result))")
        }
        if exitSniff, let (exit, selector) = implementation("BluetoothHCIExitSniffMode:outModeChangeResults:", as: ExitSniff.self) {
            var change = BluetoothHCIEventModeChangeResults()
            let result = exit(controller, selector, handle, &change)
            lines.append("exit sniff: result \(String(format: "0x%08x", result)) mode \(change.mode) interval \(change.modeInterval)")
        }
        return lines.joined(separator: "\n")
    }
}

/// Experimental: asks macOS to treat the Wiimote's link as high priority when the radio is shared
/// with Wi-Fi and other Bluetooth traffic. Undocumented; the effect has to be measured, not assumed.
public enum LinkTuning {
    /// Returns a one-line description of what happened, for the log.
    @discardableResult
    public static func setHighPriority(_ on: Bool) -> String {
        let devices = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        guard let device = devices.first(where: { Pairing.isWiimote(name: $0.name, classOfDevice: $0.classOfDevice) && $0.isConnected() }) else {
            return "no connected Wiimote"
        }
        guard device.responds(to: NSSelectorFromString("setHighPriority:")), device.responds(to: NSSelectorFromString("highPriority")) else {
            return "high priority is not supported on this macOS"
        }
        let before = device.value(forKey: "highPriority") as? Bool ?? false
        device.setValue(on, forKey: "highPriority")
        let after = device.value(forKey: "highPriority") as? Bool ?? false
        return "highPriority \(before) -> \(after)"
    }
}
