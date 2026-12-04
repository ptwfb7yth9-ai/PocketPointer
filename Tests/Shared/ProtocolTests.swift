import Foundation
import XCTest
#if os(macOS)
@testable import PocketPointerMac
#else
@testable import PocketPointeriOS
#endif

final class ProtocolTests: XCTestCase {
    func testMouseMoveRoundTripSerialization() throws {
        let original = WireMessage(
            id: 42,
            timestamp: 1234.5,
            payload: .mouseMove(MouseMovePayload(deltaX: 12.5, deltaY: -4.25))
        )

        let encoded = try MessageCodec.encode(original)
        let decoded = try MessageCodec.decode(encoded)

        XCTAssertEqual(decoded, original)
    }

    func testKeyEventWithModifiersRoundTrip() throws {
        let modifiers: ModifierFlags = [.command, .shift]
        let original = WireMessage(
            payload: .keyEvent(KeyEventPayload(
                keyCode: MacKeyCode.c.rawValue,
                action: .down,
                modifiers: modifiers
            ))
        )

        let encoded = try MessageCodec.encode(original)
        let decoded = try MessageCodec.decode(encoded)
        XCTAssertEqual(decoded, original)
    }

    func testRejectsUnsupportedProtocolVersion() throws {
        let futureMessage = WireMessage(
            version: 99,
            payload: .heartbeat(HeartbeatPayload(sentAt: 100.0, isAck: false))
        )

        XCTAssertThrowsError(try MessageCodec.validate(futureMessage)) { error in
            XCTAssertEqual(
                error as? MessageValidationError,
                .unsupportedVersion(received: 99, supported: PocketPointerProtocol.currentVersion)
            )
        }
    }

    func testRejectsNonFiniteAndOutOfRangeMouseDelta() {
        let nanMessage = WireMessage(payload: .mouseMove(MouseMovePayload(deltaX: .nan, deltaY: 0)))
        XCTAssertThrowsError(try MessageCodec.validate(nanMessage)) { error in
            XCTAssertEqual(error as? MessageValidationError, .invalidMouseDelta)
        }

        let hugeMessage = WireMessage(payload: .mouseMove(MouseMovePayload(deltaX: 50_000, deltaY: 0)))
        XCTAssertThrowsError(try MessageCodec.validate(hugeMessage)) { error in
            XCTAssertEqual(error as? MessageValidationError, .invalidMouseDelta)
        }
    }

    func testRejectsInvalidKeyCodeAndOversizedText() {
        let badKey = WireMessage(payload: .keyEvent(KeyEventPayload(keyCode: 0xFF, action: .down)))
        XCTAssertThrowsError(try MessageCodec.validate(badKey)) { error in
            XCTAssertEqual(error as? MessageValidationError, .invalidKeyCode(0xFF))
        }

        let longText = String(repeating: "a", count: PocketPointerProtocol.maxTextInputLength + 1)
        let textMsg = WireMessage(payload: .textInput(TextInputPayload(text: longText)))
        XCTAssertThrowsError(try MessageCodec.validate(textMsg)) { error in
            XCTAssertEqual(
                error as? MessageValidationError,
                .textTooLong(length: longText.count, maxLength: PocketPointerProtocol.maxTextInputLength)
            )
        }
    }

    func testRejectsMalformedJSON() {
        let garbage = Data("{not valid json".utf8)
        XCTAssertThrowsError(try MessageCodec.decode(garbage)) { error in
            if case .decodingFailed = error as? MessageValidationError {
                // expected
            } else {
                XCTFail("Expected decodingFailed, got \(error)")
            }
        }
    }

    func testPairingCryptoECDHAndChallengeResponse() throws {
        let clientPriv = PairingCrypto.makeEphemeralKeyPair()
        let serverPriv = PairingCrypto.makeEphemeralKeyPair()
        let salt = try PairingCrypto.randomBytes(count: 32)

        let clientSecret = try PairingCrypto.deriveSharedSecret(
            privateKey: clientPriv,
            peerPublicKeyBase64: serverPriv.publicKey.rawRepresentation.base64EncodedString(),
            salt: salt
        )
        let serverSecret = try PairingCrypto.deriveSharedSecret(
            privateKey: serverPriv,
            peerPublicKeyBase64: clientPriv.publicKey.rawRepresentation.base64EncodedString(),
            salt: salt
        )

        XCTAssertEqual(clientSecret, serverSecret)
        XCTAssertEqual(clientSecret.count, 32)

        let code = "482915"
        let proof = PairingCrypto.pairingProof(
            sharedSecret: clientSecret,
            pairingCode: code,
            clientID: "iphone-1",
            macID: "mac-1"
        )
        XCTAssertTrue(PairingCrypto.verifyPairingProof(
            proof,
            sharedSecret: serverSecret,
            pairingCode: "482 915",
            clientID: "iphone-1",
            macID: "mac-1"
        ))
        XCTAssertFalse(PairingCrypto.verifyPairingProof(
            proof,
            sharedSecret: serverSecret,
            pairingCode: "000000",
            clientID: "iphone-1",
            macID: "mac-1"
        ))

        let nonce = PairingCrypto.generateNonce()
        let signature = PairingCrypto.authSignature(
            sharedSecret: clientSecret,
            nonce: nonce,
            clientID: "iphone-1",
            macID: "mac-1"
        )
        XCTAssertTrue(PairingCrypto.verifyAuthSignature(
            signature,
            sharedSecret: serverSecret,
            nonce: nonce,
            clientID: "iphone-1",
            macID: "mac-1"
        ))
        XCTAssertFalse(PairingCrypto.verifyAuthSignature(
            signature,
            sharedSecret: serverSecret,
            nonce: "different-nonce",
            clientID: "iphone-1",
            macID: "mac-1"
        ))
    }

    func testRequiresAuthenticationClassification() {
        XCTAssertTrue(MessagePayload.mouseMove(.init(deltaX: 1, deltaY: 1)).requiresAuthentication)
        XCTAssertTrue(MessagePayload.mouseButton(.init(button: .left, action: .click)).requiresAuthentication)
        XCTAssertTrue(MessagePayload.scroll(.init(deltaX: 0, deltaY: 10)).requiresAuthentication)
        XCTAssertTrue(MessagePayload.keyEvent(.init(keyCode: 0, action: .down)).requiresAuthentication)
        XCTAssertTrue(MessagePayload.textInput(.init(text: "hi")).requiresAuthentication)
        XCTAssertTrue(MessagePayload.mediaControl(.init(command: .mute)).requiresAuthentication)
        XCTAssertTrue(MessagePayload.systemAction(.init(action: .spotlight)).requiresAuthentication)

        XCTAssertFalse(MessagePayload.hello(.init(clientID: "c", clientName: "iPhone", appVersion: "1.0")).requiresAuthentication)
        XCTAssertFalse(MessagePayload.heartbeat(.init(sentAt: 0)).requiresAuthentication)
    }

    func testLengthPrefixedUSBFrameCodecHandlesChunkedAndBatchedStreams() throws {
        let msg1 = WireMessage(payload: .mouseMove(.init(deltaX: 5.5, deltaY: -3.25)))
        let msg2 = WireMessage(payload: .keyEvent(.init(keyCode: MacKeyCode.space.rawValue, action: .down, modifiers: [.command])))

        let frame1 = try LengthPrefixedFrameDecoder.encodeMessage(msg1)
        let frame2 = try LengthPrefixedFrameDecoder.encodeMessage(msg2)
        var combined = Data()
        combined.append(frame1)
        combined.append(frame2)

        // Feed byte-by-byte / small arbitrary slices to verify stream reassembly
        var decoder = LengthPrefixedFrameDecoder()
        var decoded: [WireMessage] = []
        var offset = 0
        while offset < combined.count {
            let end = min(offset + 7, combined.count)
            let frames = try decoder.append(combined[offset..<end])
            for raw in frames {
                decoded.append(try MessageCodec.decode(raw))
            }
            offset = end
        }

        XCTAssertEqual(decoded, [msg1, msg2])
    }
}
