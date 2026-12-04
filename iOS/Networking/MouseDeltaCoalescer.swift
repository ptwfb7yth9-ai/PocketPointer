import Foundation

/// Coalesces rapid relative mouse deltas (e.g. 120Hz ProMotion touches) onto a bounded send cadence
/// so cursor motion stays fluid without congesting the local Wi-Fi WebSocket buffer.
public final class MouseDeltaCoalescer: @unchecked Sendable {
    private let lock = NSLock()
    private let queue: DispatchQueue
    private let intervalNanoseconds: UInt64
    private let onFlush: @Sendable (Double, Double) -> Void

    private var pendingDX: Double = 0
    private var pendingDY: Double = 0
    private var timerScheduled: Bool = false

    public init(
        flushIntervalMs: UInt64 = 8,
        queue: DispatchQueue = DispatchQueue(label: "com.pocketpointer.ios.coalescer", qos: .userInteractive),
        onFlush: @escaping @Sendable (Double, Double) -> Void
    ) {
        self.intervalNanoseconds = flushIntervalMs * 1_000_000
        self.queue = queue
        self.onFlush = onFlush
    }

    public func enqueue(deltaX: Double, deltaY: Double) {
        guard deltaX.isFinite, deltaY.isFinite else { return }

        var shouldSchedule = false
        lock.withLock {
            pendingDX += deltaX
            pendingDY += deltaY
            if !timerScheduled {
                timerScheduled = true
                shouldSchedule = true
            }
        }

        if shouldSchedule {
            queue.asyncAfter(deadline: .now() + .nanoseconds(Int(intervalNanoseconds))) { [weak self] in
                self?.flush()
            }
        }
    }

    /// Immediately sends any accumulated mouse deltas (e.g., right before sending a click).
    public func flush() {
        let (dx, dy): (Double, Double) = lock.withLock {
            let x = pendingDX
            let y = pendingDY
            pendingDX = 0
            pendingDY = 0
            timerScheduled = false
            return (x, y)
        }

        guard abs(dx) > 0.001 || abs(dy) > 0.001 else { return }
        onFlush(dx, dy)
    }

    public func reset() {
        lock.withLock {
            pendingDX = 0
            pendingDY = 0
            timerScheduled = false
        }
    }
}
