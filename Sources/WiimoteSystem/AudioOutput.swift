import CoreAudio
import Foundation

/// The speaker or headphones sound is playing through.
public struct AudioOutput: Equatable, Sendable {
    /// Stays the same for a given device across reconnects and restarts.
    public let uid: String
    public let name: String
    /// How long after its play time a sound is actually heard, as reported by the device.
    public let latencyMs: Double

    public init(uid: String, name: String, latencyMs: Double) {
        self.uid = uid
        self.name = name
        self.latencyMs = latencyMs
    }

    /// The output currently selected in macOS, which is the one Clone Hero uses too.
    public static func current() -> AudioOutput? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let device: AudioObjectID = read(system, kAudioHardwarePropertyDefaultOutputDevice, initial: 0), device != 0,
              let uid = readString(device, kAudioDevicePropertyDeviceUID),
              let rate: Double = read(device, kAudioDevicePropertyNominalSampleRate, initial: 0), rate > 0 else { return nil }
        let output = kAudioObjectPropertyScopeOutput
        var frames: UInt32 = read(device, kAudioDevicePropertyLatency, scope: output, initial: 0) ?? 0
        if let stream = firstStream(of: device) {
            frames += read(stream, kAudioStreamPropertyLatency, initial: 0) ?? 0
        }
        return AudioOutput(uid: uid, name: readString(device, kAudioObjectPropertyName) ?? "this output",
                           latencyMs: Double(frames) / rate * 1000)
    }

    /// Calls `handler` on the main queue whenever a different output is selected, for as long as
    /// the app runs.
    public static func onChange(_ handler: @escaping () -> Void) {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main) { _, _ in handler() }
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, initial: T) -> T? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func firstStream(of device: AudioObjectID) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeOutput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        var streams = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &streams) == noErr else { return nil }
        return streams.first
    }
}
