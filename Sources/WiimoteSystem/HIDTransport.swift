import Foundation
import IOBluetooth
import IOKit.hid

/// A connected Wiimote, as raw HID reports. Reports in both directions start with the report ID.
public protocol WiimoteTransport: AnyObject {
    var onAttach: (() -> Void)? { get set }
    var onDetach: (() -> Void)? { get set }
    var onReport: (([UInt8]) -> Void)? { get set }
    func start()
    func send(_ report: [UInt8])
    /// Drops the Wiimote's Bluetooth link, which also switches the Wiimote off. `onDetach` follows
    /// once macOS notices the link is gone.
    func disconnect()
}

/// Talks to a Wiimote that macOS has already attached as a Bluetooth HID device (which it does once
/// the Wiimote is paired). The first Wiimote to attach is used; others are ignored.
///
/// Give it a queue and every callback arrives there, independent of the main thread: that is how
/// the app keeps input timing away from UI work. With no queue, callbacks arrive on the main run loop.
public final class HIDTransport: WiimoteTransport {
    public var onAttach: (() -> Void)?
    public var onDetach: (() -> Void)?
    public var onReport: (([UInt8]) -> Void)?

    private static let vendorID = 0x057e
    private static let productIDs = [0x0306, 0x0330]

    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let queue: DispatchQueue?
    private var device: IOHIDDevice?
    private var started = false

    public init(queue: DispatchQueue? = nil) {
        self.queue = queue
    }

    public func start() {
        guard !started else { return }
        started = true
        let matching = Self.productIDs.map { [kIOHIDVendorIDKey: Self.vendorID, kIOHIDProductIDKey: $0] }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            Unmanaged<HIDTransport>.fromOpaque(context!).takeUnretainedValue().attached(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            Unmanaged<HIDTransport>.fromOpaque(context!).takeUnretainedValue().removed(device)
        }, context)
        IOHIDManagerRegisterInputReportCallback(manager, { context, _, sender, _, _, report, length in
            let transport = Unmanaged<HIDTransport>.fromOpaque(context!).takeUnretainedValue()
            guard let active = transport.device, let sender,
                  Unmanaged<IOHIDDevice>.fromOpaque(sender).takeUnretainedValue() === active else { return }
            transport.onReport?(Array(UnsafeBufferPointer(start: report, count: length)))
        }, context)
        if let queue {
            IOHIDManagerSetDispatchQueue(manager, queue)
            IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            IOHIDManagerActivate(manager)
        } else {
            IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
    }

    public func send(_ report: [UInt8]) {
        guard let device, let id = report.first else { return }
        IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(id), report, report.count)
    }

    /// Call on the transport's queue (or the main thread when it has none), like every other callback.
    public func disconnect() {
        guard let device else { return }
        // For a Bluetooth HID device, macOS reports the Bluetooth address as the serial number.
        let address = IOHIDDeviceGetProperty(device, kIOHIDSerialNumberKey as CFString) as? String
        // Closing the link waits on the Bluetooth stack, so keep it off the input queue.
        DispatchQueue.global(qos: .userInitiated).async {
            Self.bluetoothDevice(address: address)?.closeConnection()
        }
    }

    private static func bluetoothDevice(address: String?) -> IOBluetoothDevice? {
        if let address, let device = IOBluetoothDevice(addressString: address), device.isConnected() {
            return device
        }
        // No usable address: fall back to whichever connected Wiimote macOS knows about.
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
        return paired.first { $0.isConnected() && Pairing.isWiimote(name: $0.name, classOfDevice: $0.classOfDevice) }
    }

    private func attached(_ newDevice: IOHIDDevice) {
        guard device == nil else { return }
        device = newDevice
        onAttach?()
    }

    private func removed(_ oldDevice: IOHIDDevice) {
        guard let device, device === oldDevice else { return }
        self.device = nil
        onDetach?()
    }
}
