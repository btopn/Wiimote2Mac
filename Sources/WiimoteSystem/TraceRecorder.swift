import AppKit
import Foundation
import WiimoteCore

/// A rolling record of the last few minutes of input, for chasing problems that come and go:
/// every controller state change, every key sent (and which app was in front), any pause in the
/// Wiimote's reports, and any moment the app's own main thread ran late. Kept in memory and written
/// to ~/Library/Logs/Wiimote2Mac/trace.log every few seconds. Off unless the `Trace` default is set.
public final class TraceRecorder {
    /// Notes arrive from the input queue and the main thread, so every access goes through the lock.
    private let lock = NSLock()
    private var storage: [String] = []
    public var lines: [String] { lock.lock(); defer { lock.unlock() }; return storage }
    private let capacity: Int
    private let url: URL?
    private let now: () -> TimeInterval
    private var lastReport: TimeInterval?
    private var timers: [Timer] = []
    private var expectedTick: TimeInterval = 0

    private static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    public init(capacity: Int = 30_000,
                url: URL? = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Wiimote2Mac/trace.log"),
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.capacity = capacity
        self.url = url
        self.now = now
    }

    public func note(_ message: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.append("\(Self.stampFormatter.string(from: Date())) \(message)")
        if storage.count > capacity { storage.removeFirst(storage.count - capacity) }
    }

    /// Call for every input report; a long silence between two reports is recorded.
    public func reportArrived() {
        let t = now()
        lock.lock()
        let last = lastReport
        lastReport = t
        lock.unlock()
        if let last, t - last > 0.030 { note("GAP \(Int(((t - last) * 1000).rounded())) ms") }
    }

    public func mainThreadWasLate(byMilliseconds ms: Int) {
        if ms >= 8 { note("HITCH \(ms) ms") }
    }

    /// Starts the main-thread lateness check and the periodic write to disk.
    public func start() {
        if let url {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Keep the previous run: relaunching the app is the natural reaction to a problem,
            // and that run is exactly the one worth reading.
            let previous = url.deletingPathExtension().appendingPathExtension("previous.log")
            _ = try? FileManager.default.replaceItemAt(previous, withItemAt: url)
        }
        note("TRACE START pid \(ProcessInfo.processInfo.processIdentifier)")
        let interval = 0.004
        expectedTick = now() + interval
        let tick = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let t = self.now()
            self.mainThreadWasLate(byMilliseconds: Int(((t - self.expectedTick) * 1000).rounded()))
            self.expectedTick = t + interval
        }
        let flush = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.flush() }
        for timer in [tick, flush] { RunLoop.main.add(timer, forMode: .common) }
        timers = [tick, flush]
    }

    public func flush() {
        guard let url else { return }
        try? (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}

/// Records each key as it is sent, with the app that was in front at that moment.
public final class TracingKeyOutput: KeyOutput {
    private let wrapped: KeyOutput
    private let trace: TraceRecorder

    public init(wrapping wrapped: KeyOutput, trace: TraceRecorder) {
        self.wrapped = wrapped
        self.trace = trace
    }

    public func post(_ event: KeyEvent) {
        trace.note("KEY \(event.keyCode) \(event.down ? "down" : "up") front=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
        wrapped.post(event)
    }
}
