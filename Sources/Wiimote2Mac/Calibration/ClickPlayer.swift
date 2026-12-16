import AVFoundation
import WiimoteCore
import WiimoteSystem

/// Plays a `ClickPattern` against `HostClock`. Each sample is worked out from the moment it will be
/// handed to the sound device, so clicks can't drift from the notes on screen.
final class ClickPlayer {
    private let engine = AVAudioEngine()
    /// How much earlier than its beat each click is played, in seconds. Written by the main thread
    /// and read by the audio thread, so it lives at a fixed address rather than in a Swift property.
    private let advance: UnsafeMutablePointer<Double>

    /// - Parameter start: when the first beat falls, on `HostClock`.
    init(pattern: ClickPattern, start: Double, advance seconds: Double) throws {
        advance = .allocate(capacity: 1)
        advance.initialize(to: seconds)
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
            throw CocoaError(.featureUnsupported)
        }
        _ = HostClock.now()       // set the clock up here, not on the audio thread
        let source = AVAudioSourceNode(format: format) { [advance] _, timestamp, frames, buffers in
            let first = HostClock.seconds(fromHostTime: timestamp.pointee.mHostTime) - start + advance.pointee
            for buffer in UnsafeMutableAudioBufferListPointer(buffers) {
                guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                for n in 0..<Int(frames) { samples[n] = pattern.sample(at: first + Double(n) / rate) }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        try engine.start()
    }

    func setAdvance(_ seconds: Double) { advance.pointee = seconds }

    func stop() { engine.stop() }

    deinit {
        engine.stop()
        advance.deallocate()
    }
}
