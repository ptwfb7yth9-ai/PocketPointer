import CoreGraphics
import Foundation

public struct TouchPointSnapshot: Equatable, Sendable {
    public let id: Int
    public let x: Double
    public let y: Double

    public init(id: Int, x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public enum SwipeDirection: Equatable, Sendable {
    case left
    case right
    case up
    case down
}

public enum TrackpadCommand: Equatable, Sendable {
    case move(deltaX: Double, deltaY: Double)
    case click(MouseButton)
    case scroll(deltaX: Double, deltaY: Double, phase: ScrollPhase)
    case pinch(zoomIn: Bool)
    case twoFingerDoubleTap
    case threeFingerSwipe(SwipeDirection)
    case scrollStateChanged(isScrolling: Bool)
}

public struct TrackpadGestureConfiguration: Equatable, Sendable {
    public var trackingSensitivity: Double
    public var accelerationMode: TrackingAccelerationMode
    public var scrollSensitivity: Double
    public var naturalScrolling: Bool
    public var tapToClick: Bool
    public var pinchToZoomEnabled: Bool
    public var twoFingerDoubleTapEnabled: Bool

    public init(
        trackingSensitivity: Double = 1.35,
        accelerationMode: TrackingAccelerationMode = .natural,
        scrollSensitivity: Double = 1.2,
        naturalScrolling: Bool = true,
        tapToClick: Bool = true,
        pinchToZoomEnabled: Bool = true,
        twoFingerDoubleTapEnabled: Bool = true
    ) {
        self.trackingSensitivity = trackingSensitivity
        self.accelerationMode = accelerationMode
        self.scrollSensitivity = scrollSensitivity
        self.naturalScrolling = naturalScrolling
        self.tapToClick = tapToClick
        self.pinchToZoomEnabled = pinchToZoomEnabled
        self.twoFingerDoubleTapEnabled = twoFingerDoubleTapEnabled
    }
}

/// Pure, deterministic multi-touch trackpad gesture state machine.
/// Processes raw touch frames (1, 2, or 3+ fingers) and emits high-level `TrackpadCommand`s
/// with accidental-click prevention, pointer acceleration, continuous scrolling, pinch zoom,
/// and three-finger workspace swipes.
public final class TrackpadGestureEngine {
    private enum SessionMode {
        case idle
        case pendingTap
        case movingCursor
        case scrolling
        case pinching
        case threeFingerTracking
        case gestureConsumed
    }

    public var configuration: TrackpadGestureConfiguration

    private var mode: SessionMode = .idle
    private var maxFingerCount: Int = 0
    private var sessionStartTime: TimeInterval = 0
    private var lastFrameTime: TimeInterval = 0
    private var startCentroid: CGPoint = .zero
    private var lastCentroid: CGPoint = .zero
    private var lastFingerCount: Int = 0
    private var totalDisplacement: Double = 0

    // Two-finger pinch anchor distance
    private var pinchAnchorDistance: Double?

    // Two-finger double-tap tracking
    private var lastTwoFingerTapTime: TimeInterval = -10.0

    // Tuning thresholds (in iOS points)
    private let tapMovementThreshold: Double = 8.0
    private let tapMaxDuration: TimeInterval = 0.26
    private let twoFingerDoubleTapWindow: TimeInterval = 0.32
    private let pinchActivationThreshold: Double = 24.0
    private let pinchStepDistance: Double = 42.0
    private let threeFingerSwipeThreshold: Double = 48.0

    public init(configuration: TrackpadGestureConfiguration = TrackpadGestureConfiguration()) {
        self.configuration = configuration
    }

    /// Processes a snapshot of currently active touches on the trackpad surface.
    public func process(touches: [TouchPointSnapshot], timestamp: TimeInterval) -> [TrackpadCommand] {
        var commands: [TrackpadCommand] = []

        // Session ended: all fingers lifted
        if touches.isEmpty {
            commands.append(contentsOf: finishSession(at: timestamp))
            return commands
        }

        let count = touches.count
        let centroid = Self.centroid(of: touches)

        // Fresh touch session started
        if mode == .idle {
            mode = .pendingTap
            maxFingerCount = count
            sessionStartTime = timestamp
            lastFrameTime = timestamp
            startCentroid = centroid
            lastCentroid = centroid
            lastFingerCount = count
            totalDisplacement = 0
            pinchAnchorDistance = count == 2 ? Self.distance(between: touches[0], and: touches[1]) : nil
            return commands
        }

        maxFingerCount = max(maxFingerCount, count)
        let dt = max(0.004, min(0.1, timestamp - lastFrameTime))
        lastFrameTime = timestamp

        // If finger count changed mid-session (e.g. second finger arrived or one finger lifted during scroll),
        // re-anchor centroid cleanly so the cursor never jumps.
        if count != lastFingerCount {
            if mode == .scrolling && count < 2 {
                // Lifting one finger after scrolling transitions to gestureConsumed so the trailing
                // finger does NOT cause an accidental click or cursor jump!
                commands.append(.scroll(deltaX: 0, deltaY: 0, phase: .ended))
                commands.append(.scrollStateChanged(isScrolling: false))
                mode = .gestureConsumed
            } else if mode == .pinching && count < 2 {
                mode = .gestureConsumed
            } else if mode == .threeFingerTracking && count < 3 {
                mode = .gestureConsumed
            } else if count == 3 && mode != .gestureConsumed {
                mode = .threeFingerTracking
                startCentroid = centroid
            }

            lastCentroid = centroid
            lastFingerCount = count
            pinchAnchorDistance = count == 2 ? Self.distance(between: touches[0], and: touches[1]) : nil
            return commands
        }

        let dx = Double(centroid.x - lastCentroid.x)
        let dy = Double(centroid.y - lastCentroid.y)
        let stepDistance = hypot(dx, dy)
        totalDisplacement += stepDistance
        lastCentroid = centroid

        switch mode {
        case .idle, .gestureConsumed:
            break

        case .pendingTap:
            if count >= 3 {
                mode = .threeFingerTracking
                let netX = Double(centroid.x - startCentroid.x)
                let netY = Double(centroid.y - startCentroid.y)
                if max(abs(netX), abs(netY)) >= threeFingerSwipeThreshold {
                    let direction: SwipeDirection
                    if abs(netX) >= abs(netY) {
                        direction = netX > 0 ? .right : .left
                    } else {
                        direction = netY > 0 ? .down : .up
                    }
                    commands.append(.threeFingerSwipe(direction))
                    mode = .gestureConsumed
                }
                return commands
            }

            if count == 2 {
                // Check for pinch first if enabled
                if configuration.pinchToZoomEnabled, let anchor = pinchAnchorDistance {
                    let currentDist = Self.distance(between: touches[0], and: touches[1])
                    let pinchDelta = currentDist - anchor
                    if abs(pinchDelta) >= pinchActivationThreshold && totalDisplacement < abs(pinchDelta) * 1.4 {
                        mode = .pinching
                        if abs(pinchDelta) >= pinchStepDistance {
                            commands.append(.pinch(zoomIn: pinchDelta > 0))
                            pinchAnchorDistance = currentDist
                        }
                        return commands
                    }
                }

                if totalDisplacement >= tapMovementThreshold {
                    mode = .scrolling
                    commands.append(.scrollStateChanged(isScrolling: true))
                    let scaled = scaledScrollDelta(dx: dx, dy: dy)
                    commands.append(.scroll(deltaX: scaled.x, deltaY: scaled.y, phase: .began))
                }
            } else if count == 1 {
                if totalDisplacement >= tapMovementThreshold {
                    mode = .movingCursor
                    let scaled = scaledPointerDelta(dx: dx, dy: dy, dt: dt)
                    commands.append(.move(deltaX: scaled.x, deltaY: scaled.y))
                }
            }

        case .movingCursor:
            guard count == 1, maxFingerCount == 1 else { break }
            if abs(dx) > 0.0001 || abs(dy) > 0.0001 {
                let scaled = scaledPointerDelta(dx: dx, dy: dy, dt: dt)
                commands.append(.move(deltaX: scaled.x, deltaY: scaled.y))
            }

        case .scrolling:
            guard count == 2 else { break }
            if abs(dx) > 0.0001 || abs(dy) > 0.0001 {
                let scaled = scaledScrollDelta(dx: dx, dy: dy)
                commands.append(.scroll(deltaX: scaled.x, deltaY: scaled.y, phase: .changed))
            }

        case .pinching:
            guard count == 2, configuration.pinchToZoomEnabled else { break }
            let currentDist = Self.distance(between: touches[0], and: touches[1])
            if let anchor = pinchAnchorDistance {
                let delta = currentDist - anchor
                if abs(delta) >= pinchStepDistance {
                    commands.append(.pinch(zoomIn: delta > 0))
                    pinchAnchorDistance = currentDist
                }
            } else {
                pinchAnchorDistance = currentDist
            }

        case .threeFingerTracking:
            guard count >= 3 else { break }
            let netX = Double(centroid.x - startCentroid.x)
            let netY = Double(centroid.y - startCentroid.y)
            if max(abs(netX), abs(netY)) >= threeFingerSwipeThreshold {
                let direction: SwipeDirection
                if abs(netX) >= abs(netY) {
                    direction = netX > 0 ? .right : .left
                } else {
                    direction = netY > 0 ? .down : .up
                }
                commands.append(.threeFingerSwipe(direction))
                mode = .gestureConsumed
            }
        }

        return commands
    }

    public func cancel() -> [TrackpadCommand] {
        var commands: [TrackpadCommand] = []
        if mode == .scrolling {
            commands.append(.scroll(deltaX: 0, deltaY: 0, phase: .cancelled))
            commands.append(.scrollStateChanged(isScrolling: false))
        }
        resetSession()
        return commands
    }

    // MARK: - Private Helpers

    private func finishSession(at timestamp: TimeInterval) -> [TrackpadCommand] {
        var commands: [TrackpadCommand] = []
        let duration = timestamp - sessionStartTime

        switch mode {
        case .pendingTap:
            let withinTapWindow = duration <= tapMaxDuration && totalDisplacement < tapMovementThreshold
            if withinTapWindow {
                if maxFingerCount == 1 && configuration.tapToClick {
                    commands.append(.click(.left))
                } else if maxFingerCount == 2 {
                    if configuration.twoFingerDoubleTapEnabled &&
                       (timestamp - lastTwoFingerTapTime) <= twoFingerDoubleTapWindow {
                        lastTwoFingerTapTime = -10.0
                        commands.append(.twoFingerDoubleTap)
                    } else {
                        lastTwoFingerTapTime = timestamp
                        commands.append(.click(.right))
                    }
                }
            }

        case .scrolling:
            commands.append(.scroll(deltaX: 0, deltaY: 0, phase: .ended))
            commands.append(.scrollStateChanged(isScrolling: false))

        case .idle, .movingCursor, .pinching, .threeFingerTracking, .gestureConsumed:
            break
        }

        resetSession()
        return commands
    }

    private func resetSession() {
        mode = .idle
        maxFingerCount = 0
        lastFingerCount = 0
        totalDisplacement = 0
        pinchAnchorDistance = nil
    }

    public func scaledPointerDelta(dx: Double, dy: Double, dt: TimeInterval) -> (x: Double, y: Double) {
        let speed = hypot(dx, dy) / max(dt, 0.004)
        let accelFactor: Double

        switch configuration.accelerationMode {
        case .off:
            accelFactor = 1.0
        case .natural:
            accelFactor = 0.72 + 1.45 * (1.0 - exp(-speed / 420.0))
        case .precision:
            accelFactor = 0.50 + 1.15 * (1.0 - exp(-speed / 620.0))
        }

        let gain = configuration.trackingSensitivity * accelFactor
        return (dx * gain, dy * gain)
    }

    private func scaledScrollDelta(dx: Double, dy: Double) -> (x: Double, y: Double) {
        // In macOS pixel scroll events: positive wheel1 scrolls content down (i.e. finger moving down
        // in Natural Scrolling). Flip sign when Classic scrolling is selected.
        let sign: Double = configuration.naturalScrolling ? 1.0 : -1.0
        let scale = configuration.scrollSensitivity * 2.2 * sign
        return (dx * scale, dy * scale)
    }

    private static func centroid(of touches: [TouchPointSnapshot]) -> CGPoint {
        guard !touches.isEmpty else { return .zero }
        var sumX = 0.0
        var sumY = 0.0
        for t in touches {
            sumX += t.x
            sumY += t.y
        }
        let count = Double(touches.count)
        return CGPoint(x: sumX / count, y: sumY / count)
    }

    private static func distance(between a: TouchPointSnapshot, and b: TouchPointSnapshot) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }
}
