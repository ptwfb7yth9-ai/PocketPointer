import Foundation

public enum MessageValidationError: Error, Equatable, LocalizedError, Sendable {
    case frameTooLarge(size: Int, maxSize: Int)
    case unsupportedVersion(received: Int, supported: Int)
    case decodingFailed(String)
    case invalidMouseDelta
    case invalidScrollDelta
    case invalidKeyCode(UInt16)
    case emptyClientID
    case textTooLong(length: Int, maxLength: Int)
    case invalidPairingField

    public var errorDescription: String? {
        switch self {
        case .frameTooLarge(let size, let max):
            return "Message frame size (\(size) bytes) exceeds limit (\(max) bytes)."
        case .unsupportedVersion(let received, let supported):
            return "Unsupported protocol version \(received). Expected \(supported)."
        case .decodingFailed(let detail):
            return "Malformed message: \(detail)"
        case .invalidMouseDelta:
            return "Mouse delta contains non-finite or out-of-range values."
        case .invalidScrollDelta:
            return "Scroll delta contains non-finite or out-of-range values."
        case .invalidKeyCode(let code):
            return "Key code \(code) is outside valid macOS virtual key code range."
        case .emptyClientID:
            return "Client identifier must not be empty."
        case .textTooLong(let length, let max):
            return "Text payload length (\(length)) exceeds maximum (\(max))."
        case .invalidPairingField:
            return "Pairing field is missing or malformed."
        }
    }
}

/// Validates wire messages and handles safe JSON encoding/decoding.
public enum MessageCodec {
    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = []
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        JSONDecoder()
    }

    public static func encode(_ message: WireMessage) throws -> Data {
        try validate(message)
        let data = try makeEncoder().encode(message)
        guard data.count <= PocketPointerProtocol.maxFrameSizeBytes else {
            throw MessageValidationError.frameTooLarge(
                size: data.count,
                maxSize: PocketPointerProtocol.maxFrameSizeBytes
            )
        }
        return data
    }

    public static func decode(_ data: Data) throws -> WireMessage {
        guard data.count <= PocketPointerProtocol.maxFrameSizeBytes else {
            throw MessageValidationError.frameTooLarge(
                size: data.count,
                maxSize: PocketPointerProtocol.maxFrameSizeBytes
            )
        }

        let message: WireMessage
        do {
            message = try makeDecoder().decode(WireMessage.self, from: data)
        } catch {
            throw MessageValidationError.decodingFailed(error.localizedDescription)
        }

        try validate(message)
        return message
    }

    public static func validate(_ message: WireMessage) throws {
        guard message.version == PocketPointerProtocol.currentVersion else {
            throw MessageValidationError.unsupportedVersion(
                received: message.version,
                supported: PocketPointerProtocol.currentVersion
            )
        }

        switch message.payload {
        case .hello(let payload):
            if payload.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw MessageValidationError.emptyClientID
            }

        case .pairRequest(let payload):
            if payload.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw MessageValidationError.emptyClientID
            }
            if Data(base64Encoded: payload.clientPublicKey)?.count != 32 {
                throw MessageValidationError.invalidPairingField
            }

        case .pairChallenge(let payload):
            if Data(base64Encoded: payload.serverPublicKey)?.count != 32 ||
               Data(base64Encoded: payload.salt)?.count != 32 {
                throw MessageValidationError.invalidPairingField
            }

        case .pairVerify(let payload):
            if payload.clientID.isEmpty || Data(base64Encoded: payload.proof)?.count != 32 {
                throw MessageValidationError.invalidPairingField
            }

        case .authRequest(let payload):
            if payload.clientID.isEmpty || Data(base64Encoded: payload.signature)?.count != 32 {
                throw MessageValidationError.invalidPairingField
            }

        case .mouseMove(let payload):
            guard payload.deltaX.isFinite,
                  payload.deltaY.isFinite,
                  abs(payload.deltaX) <= PocketPointerProtocol.maxMouseDelta,
                  abs(payload.deltaY) <= PocketPointerProtocol.maxMouseDelta else {
                throw MessageValidationError.invalidMouseDelta
            }

        case .scroll(let payload):
            guard payload.deltaX.isFinite,
                  payload.deltaY.isFinite,
                  abs(payload.deltaX) <= PocketPointerProtocol.maxScrollDelta,
                  abs(payload.deltaY) <= PocketPointerProtocol.maxScrollDelta else {
                throw MessageValidationError.invalidScrollDelta
            }

        case .keyEvent(let payload):
            guard payload.keyCode <= PocketPointerProtocol.maxKeyCode else {
                throw MessageValidationError.invalidKeyCode(payload.keyCode)
            }

        case .textInput(let payload):
            guard payload.text.count <= PocketPointerProtocol.maxTextInputLength else {
                throw MessageValidationError.textTooLong(
                    length: payload.text.count,
                    maxLength: PocketPointerProtocol.maxTextInputLength
                )
            }

        case .helloAck, .pairResult, .authResult, .mouseButton,
             .mediaControl, .systemAction, .heartbeat, .serverStatus,
             .disconnect, .error:
            break
        }
    }
}
