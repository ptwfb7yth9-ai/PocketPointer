import Foundation

/// Pure exponential backoff reconnection policy used by `PocketPointerClient`.
public struct ReconnectionPolicy: Sendable, Equatable {
    public let baseDelay: TimeInterval
    public let maxDelay: TimeInterval
    public let maxAttempts: Int
    public private(set) var attemptCount: Int = 0

    public init(
        baseDelay: TimeInterval = 1.0,
        maxDelay: TimeInterval = 12.0,
        maxAttempts: Int = 10
    ) {
        self.baseDelay = baseDelay
        self.maxDelay = maxDelay
        self.maxAttempts = maxAttempts
    }

    public var canRetry: Bool {
        attemptCount < maxAttempts
    }

    public mutating func nextDelay() -> TimeInterval? {
        guard canRetry else { return nil }
        let exponent = Double(attemptCount)
        let delay = min(baseDelay * pow(2.0, exponent), maxDelay)
        attemptCount += 1
        return delay
    }

    public mutating func reset() {
        attemptCount = 0
    }
}

/// Pure connection state reducer for deterministic testing of client state transitions.
public enum ConnectionEvent: Equatable, Sendable {
    case startSearching
    case beginConnecting(macName: String)
    case pairingRequired(macName: String)
    case authenticated(macName: String)
    case macBusy(macName: String, activeControllerName: String)
    case connectionDropped(macName: String, reason: String?)
    case userDisconnected
}

public enum ConnectionStateReducer {
    public static func reduce(state: ConnectionState, event: ConnectionEvent) -> ConnectionState {
        switch event {
        case .startSearching:
            return .searching
        case .beginConnecting(let macName):
            return .connecting(macName: macName)
        case .pairingRequired(let macName):
            return .awaitingPairing(macName: macName)
        case .authenticated(let macName):
            return .connected(macName: macName)
        case .macBusy(let macName, let activeControllerName):
            return .busy(macName: macName, activeControllerName: activeControllerName)
        case .connectionDropped(let macName, let reason):
            if case .disconnected = state {
                return .disconnected
            }
            if case .busy = state {
                return state
            }
            return .connectionLost(macName: macName, reason: reason)
        case .userDisconnected:
            return .disconnected
        }
    }
}
