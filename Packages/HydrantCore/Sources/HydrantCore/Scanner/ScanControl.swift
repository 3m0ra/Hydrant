import Foundation

/// Pause, resume and cancel switch shared between the interface and a running scan.
public final class ScanControl: @unchecked Sendable {
    // Safe: every access to the two flags happens while holding `condition`.
    private let condition = NSCondition()
    private var paused = false
    private var cancelled = false

    public init() {}

    public func pause() { condition.withLock { paused = true } }

    public func resume() {
        condition.withLock {
            paused = false
            condition.broadcast()
        }
    }

    public func cancel() {
        condition.withLock {
            cancelled = true
            condition.broadcast()
        }
    }

    public var isPaused: Bool { condition.withLock { paused } }

    /// Blocks while paused; throws once cancelled.
    func checkpoint() throws {
        condition.lock()
        defer { condition.unlock() }
        while paused && !cancelled { condition.wait() }
        if cancelled { throw CancellationError() }
    }
}

/// Runs blocking file work away from the cooperative thread pool.
func runBlocking<T: Sendable>(control: ScanControl, _ work: @escaping @Sendable () throws -> T) async throws -> T {
    try await withTaskCancellationHandler {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result(catching: work))
            }
        }
    } onCancel: {
        control.cancel()
    }
}
