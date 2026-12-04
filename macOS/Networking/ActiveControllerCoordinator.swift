import Foundation

/// Single-controller arbitration coordinator shared between Wi-Fi (`PocketPointerServer`)
/// and USB (`USBMuxBridge`) on macOS.
///
/// Guarantees:
/// 1. Only one device controls Mac input at any time across Wi-Fi and USB.
/// 2. Background auto-reconnects from a second device (`takeOver == false`) are cleanly
///    rejected with `.busy` instead of stealing control.
/// 3. The same device (`same clientID`) can seamlessly upgrade or fail over between Wi-Fi and USB.
/// 4. An explicit user takeover (`takeOver == true`) cleanly displaces the previous device
///    with `suppressReconnect = true` so the two devices never fight over control.
public final class ActiveControllerCoordinator: @unchecked Sendable {
    public struct ActiveController: Equatable, Sendable {
        public let sessionID: UUID
        public let clientID: String
        public let clientName: String
        public let transport: ConnectionTransport
    }

    public enum ClaimResult: Equatable, Sendable {
        case granted
        case busy(activeControllerName: String, activeTransport: ConnectionTransport)
    }

    private struct Entry {
        let controller: ActiveController
        let displace: @Sendable (_ reason: String, _ suppressReconnect: Bool) -> Void
    }

    private let lock = NSLock()
    private var current: Entry?

    public init() {}

    public var activeController: ActiveController? {
        lock.withLock { current?.controller }
    }

    /// Attempts to claim exclusive input control for a session.
    public func claimControl(
        sessionID: UUID,
        clientID: String,
        clientName: String,
        transport: ConnectionTransport,
        takeOver: Bool,
        displaceHandler: @escaping @Sendable (_ reason: String, _ suppressReconnect: Bool) -> Void
    ) -> ClaimResult {
        var displacedCallback: (@Sendable (_ reason: String, _ suppressReconnect: Bool) -> Void)?
        var displaceReason: String = ""
        var suppressReconnect: Bool = false

        let result: ClaimResult = lock.withLock {
            if let existing = current {
                if existing.controller.sessionID == sessionID {
                    return .granted
                }

                // Same physical device switching transports (e.g., Wi-Fi -> USB or reconnect).
                if existing.controller.clientID == clientID {
                    displacedCallback = existing.displace
                    displaceReason = "Switched to \(transport.label)"
                    suppressReconnect = false
                    current = Entry(
                        controller: ActiveController(
                            sessionID: sessionID,
                            clientID: clientID,
                            clientName: clientName,
                            transport: transport
                        ),
                        displace: displaceHandler
                    )
                    return .granted
                }

                // Different device attempting to connect without explicit user takeover -> reject!
                if !takeOver {
                    return .busy(
                        activeControllerName: existing.controller.clientName,
                        activeTransport: existing.controller.transport
                    )
                }

                // Explicit user takeover -> displace previous controller and suppress its auto-reconnect.
                displacedCallback = existing.displace
                displaceReason = "Control switched to \(clientName)"
                suppressReconnect = true
            }

            current = Entry(
                controller: ActiveController(
                    sessionID: sessionID,
                    clientID: clientID,
                    clientName: clientName,
                    transport: transport
                ),
                displace: displaceHandler
            )
            return .granted
        }

        if let displacedCallback {
            displacedCallback(displaceReason, suppressReconnect)
        }

        return result
    }

    public func releaseControl(sessionID: UUID) {
        lock.withLock {
            if current?.controller.sessionID == sessionID {
                current = nil
            }
        }
    }

    public func isSessionActive(_ sessionID: UUID) -> Bool {
        lock.withLock { current?.controller.sessionID == sessionID }
    }
}
