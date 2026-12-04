import CryptoKit
import Foundation
import Security

public enum PairingCryptoError: Error, LocalizedError, Sendable {
    case invalidPublicKey
    case randomGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .invalidPublicKey:
            return "Invalid Curve25519 public key."
        case .randomGenerationFailed:
            return "Failed to generate cryptographically secure random bytes."
        }
    }
}

/// Cryptographic primitives for local-network pairing (Curve25519 ECDH + HKDF + HMAC-SHA256)
/// and persistent challenge-response authentication.
public enum PairingCrypto {
    private static let hkdfInfo = Data("PocketPointer-Pairing-v1".utf8)

    public static func randomBytes(count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        guard status == errSecSuccess else {
            throw PairingCryptoError.randomGenerationFailed
        }
        return Data(bytes)
    }

    public static func generateNonce() -> String {
        let data = (try? randomBytes(count: 32)) ?? Data(UUID().uuidString.utf8)
        return data.base64EncodedString()
    }

    public static func generatePairingCode(length: Int = PocketPointerProtocol.pairingCodeLength) -> String {
        var digits = ""
        digits.reserveCapacity(length)
        for _ in 0..<length {
            let value = Int.random(in: 0...9)
            digits.append(String(value))
        }
        return digits
    }

    public static func makeEphemeralKeyPair() -> Curve25519.KeyAgreement.PrivateKey {
        Curve25519.KeyAgreement.PrivateKey()
    }

    public static func deriveSharedSecret(
        privateKey: Curve25519.KeyAgreement.PrivateKey,
        peerPublicKeyBase64: String,
        salt: Data
    ) throws -> Data {
        guard let rawKey = Data(base64Encoded: peerPublicKeyBase64),
              let peerPublicKey = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: rawKey) else {
            throw PairingCryptoError.invalidPublicKey
        }

        let agreement = try privateKey.sharedSecretFromKeyAgreement(with: peerPublicKey)
        let symmetricKey = agreement.hkdfDerivedSymmetricKey(
            using: SHA256.self,
            salt: salt,
            sharedInfo: hkdfInfo,
            outputByteCount: 32
        )
        return symmetricKey.withUnsafeBytes { Data($0) }
    }

    /// Computes a proof binding the 6-digit pairing code to the ECDH-derived key and device IDs.
    public static func pairingProof(
        sharedSecret: Data,
        pairingCode: String,
        clientID: String,
        macID: String
    ) -> String {
        let normalizedCode = pairingCode.filter(\.isNumber)
        let message = Data("pair:\(normalizedCode):\(clientID):\(macID)".utf8)
        let key = SymmetricKey(data: sharedSecret)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: key)
        return Data(mac).base64EncodedString()
    }

    public static func verifyPairingProof(
        _ proofBase64: String,
        sharedSecret: Data,
        pairingCode: String,
        clientID: String,
        macID: String
    ) -> Bool {
        guard let received = Data(base64Encoded: proofBase64) else { return false }
        let normalizedCode = pairingCode.filter(\.isNumber)
        let message = Data("pair:\(normalizedCode):\(clientID):\(macID)".utf8)
        let key = SymmetricKey(data: sharedSecret)
        return HMAC<SHA256>.isValidAuthenticationCode(received, authenticating: message, using: key)
    }

    /// Computes HMAC-SHA256 challenge-response signature for persistent paired authentication.
    public static func authSignature(
        sharedSecret: Data,
        nonce: String,
        clientID: String,
        macID: String
    ) -> String {
        let message = Data("auth:\(nonce):\(clientID):\(macID)".utf8)
        let key = SymmetricKey(data: sharedSecret)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: key)
        return Data(mac).base64EncodedString()
    }

    public static func verifyAuthSignature(
        _ signatureBase64: String,
        sharedSecret: Data,
        nonce: String,
        clientID: String,
        macID: String
    ) -> Bool {
        guard let received = Data(base64Encoded: signatureBase64) else { return false }
        let message = Data("auth:\(nonce):\(clientID):\(macID)".utf8)
        let key = SymmetricKey(data: sharedSecret)
        return HMAC<SHA256>.isValidAuthenticationCode(received, authenticating: message, using: key)
    }
}
