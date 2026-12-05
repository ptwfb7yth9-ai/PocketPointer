import Foundation

/// Pure, deterministic state machine for the one-finger vertical edge scroll strip.
/// Converts vertical single-finger touch deltas into continuous macOS scroll commands
/// respecting the user's independent scroll strip sensitivity and Natural Scrolling preference.
public final class EdgeScrollEngine {
    public var sensitivity: Double
    public var naturalScrolling: Bool

    private var isActive: Bool = false
    private var hasEmittedBegin: Bool = false
    private var lastY: Double = 0
    private var accumulatedDisplacement: Double = 0

    /// Small dead-zone (in iOS points) before emitting `.began` so accidental brief touches don't jitter.
    private let activationThreshold: Double = 2.0

    public init(sensitivity: Double = 1.2, naturalScrolling: Bool = true) {
        self.sensitivity = sensitivity
        self.naturalScrolling = naturalScrolling
    }

    public func begin(y: Double) {
        isActive = true
        hasEmittedBegin = false
        lastY = y
        accumulatedDisplacement = 0
    }

    public func move(y: Double) -> [TrackpadCommand] {
        guard isActive else { return [] }
        let dy = y - lastY
        lastY = y
        guard abs(dy) > 0.0001 else { return [] }

        accumulatedDisplacement += abs(dy)
        guard hasEmittedBegin || accumulatedDisplacement >= activationThreshold else {
            return []
        }

        let scaledY = scaledVerticalDelta(dy)
        if !hasEmittedBegin {
            hasEmittedBegin = true
            return [
                .scrollStateChanged(isScrolling: true),
                .scroll(deltaX: 0, deltaY: scaledY, phase: .began),
            ]
        }

        return [.scroll(deltaX: 0, deltaY: scaledY, phase: .changed)]
    }

    public func end() -> [TrackpadCommand] {
        defer { reset() }
        guard isActive && hasEmittedBegin else { return [] }
        return [
            .scroll(deltaX: 0, deltaY: 0, phase: .ended),
            .scrollStateChanged(isScrolling: false),
        ]
    }

    public func cancel() -> [TrackpadCommand] {
        defer { reset() }
        guard isActive && hasEmittedBegin else { return [] }
        return [
            .scroll(deltaX: 0, deltaY: 0, phase: .cancelled),
            .scrollStateChanged(isScrolling: false),
        ]
    }

    public func scaledVerticalDelta(_ dy: Double) -> Double {
        let sign: Double = naturalScrolling ? 1.0 : -1.0
        return dy * sensitivity * 2.2 * sign
    }

    private func reset() {
        isActive = false
        hasEmittedBegin = false
        lastY = 0
        accumulatedDisplacement = 0
    }
}
