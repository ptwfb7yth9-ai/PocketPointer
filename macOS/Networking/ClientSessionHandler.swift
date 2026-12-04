import CryptoKit
import Foundation

/// Active pairing request shown on the Mac UI while waiting for the iPhone to confirm the 6-digit code.
public struct PendingPairingPrompt: Identifiable, Equatable, Sendable {
    public let id: String          // clientID
    public let clientName: String
    public let code: String
    public let expiresAt: Date

    public init(id: String, clientName: String, code: String, expiresAt: Date) {
        self.id = id
        self.clientName = clientName
        self.code = code
        self.expiresAt = expiresAt
    }

    public var formattedCode: String {
        guard code.count == 6 else { return code }
        let idx = code.index(code.startIndex, offsetBy: 3)
        return "\(code[..<idx]) \(code[idx...])"
    }
}

public enum ServerSessionEvent: Sendable {
    case pairingRequested(PendingPairingPrompt)
    case pairingCleared(clientID: String)
    case authenticated(clientID: String, clientName: String)
    case pairedDevicesChanged
    case disconnected(clientID: String?, reason: String?)
}

/// Protocol and authentication state machine for a single connected iPhone client on macOS.
public final class ClientSessionHandler: @unchecked Sendable {
    private enum Phase {
        case awaitingHello
        case awaitingAuth(clientID: String, clientName: String, nonce: String, takeOver: Bool)
        case awaitingPairVerify(PendingPairingState)
        case authenticated(clientID: String, clientName: String)
        case closed
    }

    private struct PendingPairingState {
        let clientID: String
        let clientName: String
        let code: String
        let derivedSecret: Data
        let expiresAt: Date
        var failedAttempts: Int
        let takeOver: Bool
    }

    private let lock = NSLock()
    public let sessionID = UUID()
    private let macID: String
    private let macName: String
    private let transport: ConnectionTransport
    private let credentialStore: CredentialStoring
    private let inputRouter: InputCommandRouter
    private let controllerCoordinator: ActiveControllerCoordinator
    private let send: @Sendable (WireMessage) -> Void
    private let onEvent: @Sendable (ServerSessionEvent) -> Void
    private let onDisplaced: @Sendable (_ reason: String, _ suppressReconnect: Bool) -> Void
    private let now: @Sendable () -> Date

    private var phase: Phase = .awaitingHello
    private var lastActivityDate: Date
    private var requestedTakeOver: Bool = false

    public init(
        macID: String,
        macName: String,
        transport: ConnectionTransport = .wifi,
        credentialStore: CredentialStoring,
        inputRouter: InputCommandRouter,
        controllerCoordinator: ActiveControllerCoordinator = ActiveControllerCoordinator(),
        now: @escaping @Sendable () -> Date = { Date() },
        send: @escaping @Sendable (WireMessage) -> Void,
        onEvent: @escaping @Sendable (ServerSessionEvent) -> Void,
        onDisplaced: (@Sendable (_ reason: String, _ suppressReconnect: Bool) -> Void)? = nil
    ) {
        self.macID = macID
        self.macName = macName
        self.transport = transport
        self.credentialStore = credentialStore
        self.inputRouter = inputRouter
        self.controllerCoordinator = controllerCoordinator
        self.now = now
        self.send = send
        self.onEvent = onEvent
        self.onDisplaced = onDisplaced ?? { _, _ in }
        self.lastActivityDate = now()
    }

    public var isAuthenticated: Bool {
        lock.withLock {
            if case .authenticated = phase { return true }
            return false
        }
    }

    public var authenticatedClientName: String? {
        lock.withLock {
            if case .authenticated(_, let name) = phase { return name }
            return nil
        }
    }

    public var authenticatedClientID: String? {
        lock.withLock {
            if case .authenticated(let id, _) = phase { return id }
            return nil
        }
    }

    public var lastActivity: Date {
        lock.withLock { lastActivityDate }
    }

    /// Handles raw frame bytes received over WebSocket.
    public func handleRawData(_ data: Data) {
        do {
            let message = try MessageCodec.decode(data)
            handleMessage(message)
        } catch let validationError as MessageValidationError {
            let code: ProtocolErrorCode
            switch validationError {
            case .unsupportedVersion:
                code = .unsupportedVersion
            default:
                code = .invalidMessage
            }
            send(WireMessage(payload: .error(ErrorPayload(
                code: code,
                message: validationError.localizedDescription
            ))))
        } catch {
            send(WireMessage(payload: .error(ErrorPayload(
                code: .invalidMessage,
                message: error.localizedDescription
            ))))
        }
    }

    public func handleMessage(_ message: WireMessage) {
        lock.withLock { lastActivityDate = now() }

        switch message.payload {
        case .hello(let payload):
            handleHello(payload)

        case .authRequest(let payload):
            handleAuthRequest(payload)

        case .pairRequest(let payload):
            handlePairRequest(payload)

        case .pairVerify(let payload):
            handlePairVerify(payload)

        case .heartbeat(let payload):
            if !payload.isAck {
                send(WireMessage(payload: .heartbeat(HeartbeatPayload(sentAt: payload.sentAt, isAck: true))))
            }

        case .disconnect(let payload):
            close(reason: payload.reason ?? "Client disconnected")

        case .mouseMove, .mouseButton, .scroll, .keyEvent, .textInput, .mediaControl, .systemAction:
            handleAuthenticatedInput(message.payload)

        case .helloAck, .pairChallenge, .pairResult, .authResult, .serverStatus, .error:
            send(WireMessage(payload: .error(ErrorPayload(
                code: .invalidMessage,
                message: "Unexpected message type sent by client."
            ))))
        }
    }

    /// Called by the Mac UI if the user clicks "Decline" on an active pairing prompt.
    public func denyPendingPairing() {
        let clientID: String? = lock.withLock {
            guard case .awaitingPairVerify(let pending) = phase else { return nil }
            phase = .awaitingHello
            return pending.clientID
        }

        guard let clientID else { return }
        send(WireMessage(payload: .pairResult(PairResultPayload(
            approved: false,
            macID: macID,
            macName: macName,
            accessibilityGranted: inputRouter.controller.hasAccessibilityPermission,
            message: "Pairing request was declined on the Mac."
        ))))
        onEvent(.pairingCleared(clientID: clientID))
    }

    public func notifyAccessibilityStatusChanged(_ granted: Bool) {
        guard isAuthenticated else { return }
        send(WireMessage(payload: .serverStatus(ServerStatusPayload(
            accessibilityGranted: granted,
            activeModifiers: inputRouter.controller.activeModifiers
        ))))
    }

    public func close(reason: String? = nil) {
        let (wasAuthenticated, pendingID, authID) = lock.withLock { () -> (Bool, String?, String?) in
            switch phase {
            case .closed:
                return (false, nil, nil)
            case .authenticated(let id, _):
                phase = .closed
                return (true, nil, id)
            case .awaitingPairVerify(let pending):
                phase = .closed
                return (false, pending.clientID, nil)
            case .awaitingAuth(let id, _, _, _):
                phase = .closed
                return (false, nil, id)
            case .awaitingHello:
                phase = .closed
                return (false, nil, nil)
            }
        }

        if wasAuthenticated {
            controllerCoordinator.releaseControl(sessionID: sessionID)
            inputRouter.handleDisconnection()
        }
        if let pendingID {
            onEvent(.pairingCleared(clientID: pendingID))
        }
        onEvent(.disconnected(clientID: authID ?? pendingID, reason: reason))
    }

    // MARK: - Protocol Handlers

    private func handleHello(_ payload: HelloPayload) {
        let trusted = credentialStore.loadPairedDevices().contains { $0.id == payload.clientID }
        let nonce = PairingCrypto.generateNonce()

        lock.withLock {
            requestedTakeOver = payload.takeOver
            phase = .awaitingAuth(
                clientID: payload.clientID,
                clientName: payload.clientName,
                nonce: nonce,
                takeOver: payload.takeOver
            )
        }

        send(WireMessage(payload: .helloAck(HelloAckPayload(
            macID: macID,
            macName: macName,
            requiresPairing: !trusted,
            nonce: nonce,
            accessibilityGranted: inputRouter.controller.hasAccessibilityPermission
        ))))
    }

    private func handleAuthRequest(_ payload: AuthRequestPayload) {
        let authContext: (clientID: String, clientName: String, nonce: String, takeOver: Bool)? = lock.withLock {
            guard case .awaitingAuth(let cid, let cname, let nonce, let takeOver) = phase else { return nil }
            return (cid, cname, nonce, takeOver)
        }

        guard let context = authContext, context.clientID == payload.clientID else {
            send(WireMessage(payload: .authResult(AuthResultPayload(
                authenticated: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: inputRouter.controller.hasAccessibilityPermission,
                errorCode: .unauthorized,
                message: "Handshake required before authentication."
            ))))
            return
        }

        guard var record = credentialStore.loadPairedDevices().first(where: { $0.id == payload.clientID }) else {
            send(WireMessage(payload: .authResult(AuthResultPayload(
                authenticated: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: inputRouter.controller.hasAccessibilityPermission,
                errorCode: .pairingRequired,
                message: "Device is not paired with this Mac."
            ))))
            return
        }

        let valid = PairingCrypto.verifyAuthSignature(
            payload.signature,
            sharedSecret: record.sharedSecret,
            nonce: context.nonce,
            clientID: payload.clientID,
            macID: macID
        )

        guard valid else {
            send(WireMessage(payload: .authResult(AuthResultPayload(
                authenticated: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: inputRouter.controller.hasAccessibilityPermission,
                errorCode: .unauthorized,
                message: "Authentication signature mismatch. Please pair again."
            ))))
            return
        }

        // Single-controller arbitration: block background devices unless same clientID or explicit takeOver.
        let claim = controllerCoordinator.claimControl(
            sessionID: sessionID,
            clientID: context.clientID,
            clientName: context.clientName,
            transport: transport,
            takeOver: context.takeOver,
            displaceHandler: onDisplaced
        )

        if case .busy(let activeName, let activeTransport) = claim {
            send(WireMessage(payload: .authResult(AuthResultPayload(
                authenticated: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: inputRouter.controller.hasAccessibilityPermission,
                errorCode: .controllerBusy,
                message: "Controlled by \(activeName) (\(activeTransport.label)).",
                activeControllerName: activeName
            ))))
            return
        }

        record.name = context.clientName
        record.lastConnectedAt = now()
        try? credentialStore.savePairedDevice(record)

        lock.withLock {
            phase = .authenticated(clientID: context.clientID, clientName: context.clientName)
        }

        send(WireMessage(payload: .authResult(AuthResultPayload(
            authenticated: true,
            macID: macID,
            macName: macName,
            accessibilityGranted: inputRouter.controller.hasAccessibilityPermission
        ))))
        onEvent(.authenticated(clientID: context.clientID, clientName: context.clientName))
        onEvent(.pairedDevicesChanged)
    }

    private func handlePairRequest(_ payload: PairRequestPayload) {
        let serverPrivateKey = PairingCrypto.makeEphemeralKeyPair()
        guard let salt = try? PairingCrypto.randomBytes(count: 32),
              let derivedSecret = try? PairingCrypto.deriveSharedSecret(
                privateKey: serverPrivateKey,
                peerPublicKeyBase64: payload.clientPublicKey,
                salt: salt
              ) else {
            send(WireMessage(payload: .error(ErrorPayload(
                code: .pairingFailed,
                message: "Unable to initialize cryptographic pairing session."
            ))))
            return
        }

        let code = PairingCrypto.generatePairingCode()
        let expiresAt = now().addingTimeInterval(PocketPointerProtocol.pairingExpirationSeconds)
        let takeOver = lock.withLock { requestedTakeOver }
        let pending = PendingPairingState(
            clientID: payload.clientID,
            clientName: payload.clientName,
            code: code,
            derivedSecret: derivedSecret,
            expiresAt: expiresAt,
            failedAttempts: 0,
            takeOver: takeOver
        )

        lock.withLock {
            phase = .awaitingPairVerify(pending)
        }

        let prompt = PendingPairingPrompt(
            id: payload.clientID,
            clientName: payload.clientName,
            code: code,
            expiresAt: expiresAt
        )
        onEvent(.pairingRequested(prompt))

        send(WireMessage(payload: .pairChallenge(PairChallengePayload(
            macID: macID,
            macName: macName,
            serverPublicKey: serverPrivateKey.publicKey.rawRepresentation.base64EncodedString(),
            salt: salt.base64EncodedString(),
            expiresInSeconds: Int(PocketPointerProtocol.pairingExpirationSeconds)
        ))))
    }

    private func handlePairVerify(_ payload: PairVerifyPayload) {
        enum VerifyOutcome {
            case noActiveSession
            case expired(clientID: String)
            case rateLimited(clientID: String)
            case wrongCode(attemptsRemaining: Int)
            case approved(clientID: String, clientName: String, secret: Data)
        }

        let outcome: VerifyOutcome = lock.withLock {
            guard case .awaitingPairVerify(var pending) = phase,
                  pending.clientID == payload.clientID else {
                return .noActiveSession
            }

            if now() > pending.expiresAt {
                phase = .awaitingHello
                return .expired(clientID: pending.clientID)
            }

            let isValid = PairingCrypto.verifyPairingProof(
                payload.proof,
                sharedSecret: pending.derivedSecret,
                pairingCode: pending.code,
                clientID: pending.clientID,
                macID: macID
            )

            if isValid {
                phase = .authenticated(clientID: pending.clientID, clientName: pending.clientName)
                return .approved(
                    clientID: pending.clientID,
                    clientName: pending.clientName,
                    secret: pending.derivedSecret
                )
            }

            pending.failedAttempts += 1
            if pending.failedAttempts >= PocketPointerProtocol.maxPairingAttempts {
                phase = .awaitingHello
                return .rateLimited(clientID: pending.clientID)
            } else {
                phase = .awaitingPairVerify(pending)
                return .wrongCode(attemptsRemaining: PocketPointerProtocol.maxPairingAttempts - pending.failedAttempts)
            }
        }

        let accessibility = inputRouter.controller.hasAccessibilityPermission

        switch outcome {
        case .noActiveSession:
            send(WireMessage(payload: .pairResult(PairResultPayload(
                approved: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: accessibility,
                message: "No active pairing session."
            ))))

        case .expired(let clientID):
            onEvent(.pairingCleared(clientID: clientID))
            send(WireMessage(payload: .pairResult(PairResultPayload(
                approved: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: accessibility,
                message: "Pairing code expired. Request a new code to try again."
            ))))

        case .rateLimited(let clientID):
            onEvent(.pairingCleared(clientID: clientID))
            send(WireMessage(payload: .error(ErrorPayload(
                code: .rateLimited,
                message: "Too many incorrect pairing codes. Please start pairing again."
            ))))
            send(WireMessage(payload: .pairResult(PairResultPayload(
                approved: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: accessibility,
                message: "Too many failed attempts."
            ))))

        case .wrongCode(let remaining):
            send(WireMessage(payload: .pairResult(PairResultPayload(
                approved: false,
                macID: macID,
                macName: macName,
                accessibilityGranted: accessibility,
                message: "Incorrect pairing code. \(remaining) attempt\(remaining == 1 ? "" : "s") remaining."
            ))))

        case .approved(let clientID, let clientName, let secret):
            let record = PairedDeviceRecord(
                id: clientID,
                name: clientName,
                sharedSecret: secret,
                pairedAt: now(),
                lastConnectedAt: now()
            )
            try? credentialStore.savePairedDevice(record)

            // Explicit user pairing always claims control (user manually typed the 6-digit code).
            _ = controllerCoordinator.claimControl(
                sessionID: sessionID,
                clientID: clientID,
                clientName: clientName,
                transport: transport,
                takeOver: true,
                displaceHandler: onDisplaced
            )

            onEvent(.pairingCleared(clientID: clientID))
            onEvent(.pairedDevicesChanged)
            onEvent(.authenticated(clientID: clientID, clientName: clientName))

            send(WireMessage(payload: .pairResult(PairResultPayload(
                approved: true,
                macID: macID,
                macName: macName,
                accessibilityGranted: accessibility
            ))))
        }
    }

    private func handleAuthenticatedInput(_ payload: MessagePayload) {
        guard isAuthenticated, controllerCoordinator.isSessionActive(sessionID) else {
            send(WireMessage(payload: .error(ErrorPayload(
                code: .unauthorized,
                message: "Authentication required before sending input events."
            ))))
            return
        }

        let result = inputRouter.dispatch(payload)
        if result == .deniedAccessibilityMissing {
            send(WireMessage(payload: .error(ErrorPayload(
                code: .accessibilityMissing,
                message: "Enable Accessibility permission for PocketPointer Mac in System Settings."
            ))))
        }
    }
}
