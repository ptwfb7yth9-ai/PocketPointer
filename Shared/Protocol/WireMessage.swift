import Foundation

/// Versioned envelope for every WebSocket message exchanged between PocketPointer iOS and macOS.
public struct WireMessage: Codable, Sendable, Equatable {
    public let version: Int
    public let id: UInt64?
    public let timestamp: Double?
    public let payload: MessagePayload

    public init(
        version: Int = PocketPointerProtocol.currentVersion,
        id: UInt64? = nil,
        timestamp: Double? = nil,
        payload: MessagePayload
    ) {
        self.version = version
        self.id = id
        self.timestamp = timestamp
        self.payload = payload
    }

    private enum CodingKeys: String, CodingKey {
        case version
        case id
        case timestamp
        case type
        case payload
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decode(Int.self, forKey: .version)
        self.id = try container.decodeIfPresent(UInt64.self, forKey: .id)
        self.timestamp = try container.decodeIfPresent(Double.self, forKey: .timestamp)
        let type = try container.decode(MessageType.self, forKey: .type)

        switch type {
        case .hello:
            self.payload = .hello(try container.decode(HelloPayload.self, forKey: .payload))
        case .helloAck:
            self.payload = .helloAck(try container.decode(HelloAckPayload.self, forKey: .payload))
        case .pairRequest:
            self.payload = .pairRequest(try container.decode(PairRequestPayload.self, forKey: .payload))
        case .pairChallenge:
            self.payload = .pairChallenge(try container.decode(PairChallengePayload.self, forKey: .payload))
        case .pairVerify:
            self.payload = .pairVerify(try container.decode(PairVerifyPayload.self, forKey: .payload))
        case .pairResult:
            self.payload = .pairResult(try container.decode(PairResultPayload.self, forKey: .payload))
        case .authRequest:
            self.payload = .authRequest(try container.decode(AuthRequestPayload.self, forKey: .payload))
        case .authResult:
            self.payload = .authResult(try container.decode(AuthResultPayload.self, forKey: .payload))
        case .mouseMove:
            self.payload = .mouseMove(try container.decode(MouseMovePayload.self, forKey: .payload))
        case .mouseButton:
            self.payload = .mouseButton(try container.decode(MouseButtonPayload.self, forKey: .payload))
        case .scroll:
            self.payload = .scroll(try container.decode(ScrollPayload.self, forKey: .payload))
        case .keyEvent:
            self.payload = .keyEvent(try container.decode(KeyEventPayload.self, forKey: .payload))
        case .textInput:
            self.payload = .textInput(try container.decode(TextInputPayload.self, forKey: .payload))
        case .mediaControl:
            self.payload = .mediaControl(try container.decode(MediaControlPayload.self, forKey: .payload))
        case .systemAction:
            self.payload = .systemAction(try container.decode(SystemActionPayload.self, forKey: .payload))
        case .heartbeat:
            self.payload = .heartbeat(try container.decode(HeartbeatPayload.self, forKey: .payload))
        case .serverStatus:
            self.payload = .serverStatus(try container.decode(ServerStatusPayload.self, forKey: .payload))
        case .disconnect:
            self.payload = .disconnect(try container.decode(DisconnectPayload.self, forKey: .payload))
        case .error:
            self.payload = .error(try container.decode(ErrorPayload.self, forKey: .payload))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(timestamp, forKey: .timestamp)
        try container.encode(payload.messageType, forKey: .type)

        switch payload {
        case .hello(let p): try container.encode(p, forKey: .payload)
        case .helloAck(let p): try container.encode(p, forKey: .payload)
        case .pairRequest(let p): try container.encode(p, forKey: .payload)
        case .pairChallenge(let p): try container.encode(p, forKey: .payload)
        case .pairVerify(let p): try container.encode(p, forKey: .payload)
        case .pairResult(let p): try container.encode(p, forKey: .payload)
        case .authRequest(let p): try container.encode(p, forKey: .payload)
        case .authResult(let p): try container.encode(p, forKey: .payload)
        case .mouseMove(let p): try container.encode(p, forKey: .payload)
        case .mouseButton(let p): try container.encode(p, forKey: .payload)
        case .scroll(let p): try container.encode(p, forKey: .payload)
        case .keyEvent(let p): try container.encode(p, forKey: .payload)
        case .textInput(let p): try container.encode(p, forKey: .payload)
        case .mediaControl(let p): try container.encode(p, forKey: .payload)
        case .systemAction(let p): try container.encode(p, forKey: .payload)
        case .heartbeat(let p): try container.encode(p, forKey: .payload)
        case .serverStatus(let p): try container.encode(p, forKey: .payload)
        case .disconnect(let p): try container.encode(p, forKey: .payload)
        case .error(let p): try container.encode(p, forKey: .payload)
        }
    }
}

public enum MessageType: String, Codable, Sendable {
    case hello
    case helloAck
    case pairRequest
    case pairChallenge
    case pairVerify
    case pairResult
    case authRequest
    case authResult
    case mouseMove
    case mouseButton
    case scroll
    case keyEvent
    case textInput
    case mediaControl
    case systemAction
    case heartbeat
    case serverStatus
    case disconnect
    case error
}

public enum MessagePayload: Sendable, Equatable {
    case hello(HelloPayload)
    case helloAck(HelloAckPayload)
    case pairRequest(PairRequestPayload)
    case pairChallenge(PairChallengePayload)
    case pairVerify(PairVerifyPayload)
    case pairResult(PairResultPayload)
    case authRequest(AuthRequestPayload)
    case authResult(AuthResultPayload)
    case mouseMove(MouseMovePayload)
    case mouseButton(MouseButtonPayload)
    case scroll(ScrollPayload)
    case keyEvent(KeyEventPayload)
    case textInput(TextInputPayload)
    case mediaControl(MediaControlPayload)
    case systemAction(SystemActionPayload)
    case heartbeat(HeartbeatPayload)
    case serverStatus(ServerStatusPayload)
    case disconnect(DisconnectPayload)
    case error(ErrorPayload)

    public var messageType: MessageType {
        switch self {
        case .hello: return .hello
        case .helloAck: return .helloAck
        case .pairRequest: return .pairRequest
        case .pairChallenge: return .pairChallenge
        case .pairVerify: return .pairVerify
        case .pairResult: return .pairResult
        case .authRequest: return .authRequest
        case .authResult: return .authResult
        case .mouseMove: return .mouseMove
        case .mouseButton: return .mouseButton
        case .scroll: return .scroll
        case .keyEvent: return .keyEvent
        case .textInput: return .textInput
        case .mediaControl: return .mediaControl
        case .systemAction: return .systemAction
        case .heartbeat: return .heartbeat
        case .serverStatus: return .serverStatus
        case .disconnect: return .disconnect
        case .error: return .error
        }
    }

    /// True for messages that control Mac input and strictly require authentication.
    public var requiresAuthentication: Bool {
        switch self {
        case .mouseMove, .mouseButton, .scroll, .keyEvent, .textInput, .mediaControl, .systemAction:
            return true
        case .hello, .helloAck, .pairRequest, .pairChallenge, .pairVerify, .pairResult,
             .authRequest, .authResult, .heartbeat, .serverStatus, .disconnect, .error:
            return false
        }
    }
}

// MARK: - Payload Definitions

public struct HelloPayload: Codable, Sendable, Equatable {
    public let clientID: String
    public let clientName: String
    public let appVersion: String
    public let takeOver: Bool

    public init(clientID: String, clientName: String, appVersion: String, takeOver: Bool = false) {
        self.clientID = clientID
        self.clientName = clientName
        self.appVersion = appVersion
        self.takeOver = takeOver
    }

    private enum CodingKeys: String, CodingKey {
        case clientID, clientName, appVersion, takeOver
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.clientID = try c.decode(String.self, forKey: .clientID)
        self.clientName = try c.decode(String.self, forKey: .clientName)
        self.appVersion = try c.decode(String.self, forKey: .appVersion)
        self.takeOver = try c.decodeIfPresent(Bool.self, forKey: .takeOver) ?? false
    }
}

public struct HelloAckPayload: Codable, Sendable, Equatable {
    public let macID: String
    public let macName: String
    public let requiresPairing: Bool
    public let nonce: String
    public let accessibilityGranted: Bool

    public init(
        macID: String,
        macName: String,
        requiresPairing: Bool,
        nonce: String,
        accessibilityGranted: Bool
    ) {
        self.macID = macID
        self.macName = macName
        self.requiresPairing = requiresPairing
        self.nonce = nonce
        self.accessibilityGranted = accessibilityGranted
    }
}

public struct PairRequestPayload: Codable, Sendable, Equatable {
    public let clientID: String
    public let clientName: String
    public let clientPublicKey: String // Base64-encoded Curve25519 public key

    public init(clientID: String, clientName: String, clientPublicKey: String) {
        self.clientID = clientID
        self.clientName = clientName
        self.clientPublicKey = clientPublicKey
    }
}

public struct PairChallengePayload: Codable, Sendable, Equatable {
    public let macID: String
    public let macName: String
    public let serverPublicKey: String // Base64-encoded Curve25519 public key
    public let salt: String            // Base64-encoded 32-byte HKDF salt
    public let expiresInSeconds: Int

    public init(
        macID: String,
        macName: String,
        serverPublicKey: String,
        salt: String,
        expiresInSeconds: Int
    ) {
        self.macID = macID
        self.macName = macName
        self.serverPublicKey = serverPublicKey
        self.salt = salt
        self.expiresInSeconds = expiresInSeconds
    }
}

public struct PairVerifyPayload: Codable, Sendable, Equatable {
    public let clientID: String
    public let proof: String // Base64 HMAC-SHA256(derivedKey, pairingCode + clientID + macID)

    public init(clientID: String, proof: String) {
        self.clientID = clientID
        self.proof = proof
    }
}

public struct PairResultPayload: Codable, Sendable, Equatable {
    public let approved: Bool
    public let macID: String
    public let macName: String
    public let accessibilityGranted: Bool
    public let message: String?

    public init(
        approved: Bool,
        macID: String,
        macName: String,
        accessibilityGranted: Bool,
        message: String? = nil
    ) {
        self.approved = approved
        self.macID = macID
        self.macName = macName
        self.accessibilityGranted = accessibilityGranted
        self.message = message
    }
}

public struct AuthRequestPayload: Codable, Sendable, Equatable {
    public let clientID: String
    public let signature: String // Base64 HMAC-SHA256(sharedSecret, nonce + clientID + macID)

    public init(clientID: String, signature: String) {
        self.clientID = clientID
        self.signature = signature
    }
}

public struct AuthResultPayload: Codable, Sendable, Equatable {
    public let authenticated: Bool
    public let macID: String
    public let macName: String
    public let accessibilityGranted: Bool
    public let errorCode: ProtocolErrorCode?
    public let message: String?
    public let activeControllerName: String?

    public init(
        authenticated: Bool,
        macID: String,
        macName: String,
        accessibilityGranted: Bool,
        errorCode: ProtocolErrorCode? = nil,
        message: String? = nil,
        activeControllerName: String? = nil
    ) {
        self.authenticated = authenticated
        self.macID = macID
        self.macName = macName
        self.accessibilityGranted = accessibilityGranted
        self.errorCode = errorCode
        self.message = message
        self.activeControllerName = activeControllerName
    }
}

public struct MouseMovePayload: Codable, Sendable, Equatable {
    public let deltaX: Double
    public let deltaY: Double

    public init(deltaX: Double, deltaY: Double) {
        self.deltaX = deltaX
        self.deltaY = deltaY
    }
}

public struct MouseButtonPayload: Codable, Sendable, Equatable {
    public let button: MouseButton
    public let action: ButtonAction

    public init(button: MouseButton, action: ButtonAction) {
        self.button = button
        self.action = action
    }
}

public struct ScrollPayload: Codable, Sendable, Equatable {
    public let deltaX: Double
    public let deltaY: Double
    public let phase: ScrollPhase
    public let isContinuous: Bool

    public init(
        deltaX: Double,
        deltaY: Double,
        phase: ScrollPhase = .changed,
        isContinuous: Bool = true
    ) {
        self.deltaX = deltaX
        self.deltaY = deltaY
        self.phase = phase
        self.isContinuous = isContinuous
    }
}

public struct KeyEventPayload: Codable, Sendable, Equatable {
    public let keyCode: UInt16
    public let action: KeyAction
    public let modifiers: ModifierFlags

    public init(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags = []) {
        self.keyCode = keyCode
        self.action = action
        self.modifiers = modifiers
    }
}

public struct TextInputPayload: Codable, Sendable, Equatable {
    public let text: String

    public init(text: String) {
        self.text = text
    }
}

public struct MediaControlPayload: Codable, Sendable, Equatable {
    public let command: MediaCommand

    public init(command: MediaCommand) {
        self.command = command
    }
}

public struct SystemActionPayload: Codable, Sendable, Equatable {
    public let action: SystemAction

    public init(action: SystemAction) {
        self.action = action
    }
}

public struct HeartbeatPayload: Codable, Sendable, Equatable {
    public let sentAt: Double
    public let isAck: Bool

    public init(sentAt: Double, isAck: Bool = false) {
        self.sentAt = sentAt
        self.isAck = isAck
    }
}

public struct ServerStatusPayload: Codable, Sendable, Equatable {
    public let accessibilityGranted: Bool
    public let activeModifiers: ModifierFlags

    public init(accessibilityGranted: Bool, activeModifiers: ModifierFlags = []) {
        self.accessibilityGranted = accessibilityGranted
        self.activeModifiers = activeModifiers
    }
}

public struct DisconnectPayload: Codable, Sendable, Equatable {
    public let reason: String?
    public let suppressReconnect: Bool

    public init(reason: String? = nil, suppressReconnect: Bool = false) {
        self.reason = reason
        self.suppressReconnect = suppressReconnect
    }

    private enum CodingKeys: String, CodingKey {
        case reason, suppressReconnect
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.reason = try c.decodeIfPresent(String.self, forKey: .reason)
        self.suppressReconnect = try c.decodeIfPresent(Bool.self, forKey: .suppressReconnect) ?? false
    }
}

public struct ErrorPayload: Codable, Sendable, Equatable {
    public let code: ProtocolErrorCode
    public let message: String

    public init(code: ProtocolErrorCode, message: String) {
        self.code = code
        self.message = message
    }
}
