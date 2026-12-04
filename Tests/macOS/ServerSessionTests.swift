import CryptoKit
import XCTest
@testable import PocketPointerMac

private final class MessageRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _messages: [WireMessage] = []
    private var _prompt: PendingPairingPrompt?

    var messages: [WireMessage] { lock.withLock { _messages } }
    var prompt: PendingPairingPrompt? { lock.withLock { _prompt } }

    func append(_ message: WireMessage) {
        lock.withLock { _messages.append(message) }
    }

    func clearMessages() {
        lock.withLock { _messages.removeAll() }
    }

    func recordPrompt(_ prompt: PendingPairingPrompt) {
        lock.withLock { _prompt = prompt }
    }
}

final class ServerSessionTests: XCTestCase {
    func testUnauthenticatedInputIsStrictlyRejected() {
        let store = InMemoryCredentialStore(localDeviceID: "mac-1")
        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)
        let recorder = MessageRecorder()

        let session = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test MacBook Pro",
            credentialStore: store,
            inputRouter: router,
            send: { recorder.append($0) },
            onEvent: { _ in }
        )

        session.handleMessage(WireMessage(payload: .mouseMove(.init(deltaX: 25, deltaY: 10))))
        session.handleMessage(WireMessage(payload: .keyEvent(.init(keyCode: MacKeyCode.a.rawValue, action: .down))))
        session.handleMessage(WireMessage(payload: .textInput(.init(text: "secret"))))

        XCTAssertTrue(controller.events.isEmpty)
        XCTAssertEqual(recorder.messages.count, 3)
        for msg in recorder.messages {
            if case .error(let err) = msg.payload {
                XCTAssertEqual(err.code, .unauthorized)
            } else {
                XCTFail("Expected unauthorized error message")
            }
        }
    }

    func testFullECDHPairingThenReconnectAuthAndDisconnectKeyRelease() throws {
        let store = InMemoryCredentialStore(localDeviceID: "mac-1")
        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)
        let recorder = MessageRecorder()

        let session1 = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test MacBook Pro",
            credentialStore: store,
            inputRouter: router,
            send: { recorder.append($0) },
            onEvent: { event in
                if case .pairingRequested(let prompt) = event {
                    recorder.recordPrompt(prompt)
                }
            }
        )

        // 1. Client says hello
        session1.handleMessage(WireMessage(payload: .hello(.init(
            clientID: "iphone-16pm",
            clientName: "iPhone 16 Pro Max",
            appVersion: "1.0"
        ))))

        guard case .helloAck(let ack) = recorder.messages.last?.payload else {
            return XCTFail("Expected helloAck")
        }
        XCTAssertTrue(ack.requiresPairing)

        // 2. Client starts Curve25519 ECDH pairing
        let clientPriv = PairingCrypto.makeEphemeralKeyPair()
        session1.handleMessage(WireMessage(payload: .pairRequest(.init(
            clientID: "iphone-16pm",
            clientName: "iPhone 16 Pro Max",
            clientPublicKey: clientPriv.publicKey.rawRepresentation.base64EncodedString()
        ))))

        guard case .pairChallenge(let challenge) = recorder.messages.last?.payload,
              let prompt = recorder.prompt,
              let salt = Data(base64Encoded: challenge.salt) else {
            return XCTFail("Expected pairChallenge and Mac pairing prompt")
        }

        let clientSecret = try PairingCrypto.deriveSharedSecret(
            privateKey: clientPriv,
            peerPublicKeyBase64: challenge.serverPublicKey,
            salt: salt
        )

        // 3. Wrong pairing code fails safely
        let wrongProof = PairingCrypto.pairingProof(
            sharedSecret: clientSecret,
            pairingCode: "000000",
            clientID: "iphone-16pm",
            macID: "mac-1"
        )
        session1.handleMessage(WireMessage(payload: .pairVerify(.init(clientID: "iphone-16pm", proof: wrongProof))))
        if case .pairResult(let res) = recorder.messages.last?.payload {
            XCTAssertFalse(res.approved)
        } else {
            XCTFail("Expected pairResult failure")
        }
        XCTAssertFalse(session1.isAuthenticated)

        // 4. Correct pairing code authenticates & persists trusted device
        let goodProof = PairingCrypto.pairingProof(
            sharedSecret: clientSecret,
            pairingCode: prompt.code,
            clientID: "iphone-16pm",
            macID: "mac-1"
        )
        session1.handleMessage(WireMessage(payload: .pairVerify(.init(clientID: "iphone-16pm", proof: goodProof))))
        if case .pairResult(let res) = recorder.messages.last?.payload {
            XCTAssertTrue(res.approved)
        } else {
            XCTFail("Expected pairResult approval")
        }
        XCTAssertTrue(session1.isAuthenticated)
        XCTAssertEqual(store.loadPairedDevices().count, 1)

        // 5. Authenticated input works, and closing session releases held keys
        session1.handleMessage(WireMessage(payload: .keyEvent(.init(keyCode: MacKeyCode.command.rawValue, action: .down))))
        XCTAssertTrue(controller.activeModifiers.contains(.command))
        session1.close(reason: "Wi-Fi dropped")
        XCTAssertTrue(controller.activeModifiers.isEmpty)
        XCTAssertTrue(controller.pressedKeys.isEmpty)

        // 6. Subsequent reconnect uses HMAC challenge-response without re-pairing!
        recorder.clearMessages()
        let session2 = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test MacBook Pro",
            credentialStore: store,
            inputRouter: router,
            send: { recorder.append($0) },
            onEvent: { _ in }
        )

        session2.handleMessage(WireMessage(payload: .hello(.init(
            clientID: "iphone-16pm",
            clientName: "iPhone 16 Pro Max",
            appVersion: "1.0"
        ))))

        guard case .helloAck(let ack2) = recorder.messages.last?.payload else {
            return XCTFail("Expected helloAck on reconnect")
        }
        XCTAssertFalse(ack2.requiresPairing)

        let sig = PairingCrypto.authSignature(
            sharedSecret: clientSecret,
            nonce: ack2.nonce,
            clientID: "iphone-16pm",
            macID: "mac-1"
        )
        session2.handleMessage(WireMessage(payload: .authRequest(.init(clientID: "iphone-16pm", signature: sig))))

        guard case .authResult(let authRes) = recorder.messages.last?.payload else {
            return XCTFail("Expected authResult")
        }
        XCTAssertTrue(authRes.authenticated)
        XCTAssertTrue(session2.isAuthenticated)
    }

    func testPairingRateLimitAndMacDenial() throws {
        let store = InMemoryCredentialStore(localDeviceID: "mac-1")
        let router = InputCommandRouter(controller: SimulatedInputController())
        let recorder = MessageRecorder()

        let session = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test Mac",
            credentialStore: store,
            inputRouter: router,
            send: { recorder.append($0) },
            onEvent: { _ in }
        )

        let clientPriv = PairingCrypto.makeEphemeralKeyPair()
        session.handleMessage(WireMessage(payload: .pairRequest(.init(
            clientID: "attacker",
            clientName: "Unknown Phone",
            clientPublicKey: clientPriv.publicKey.rawRepresentation.base64EncodedString()
        ))))

        // Submit 5 invalid proofs to hit rate limit
        let badProof = Data(repeating: 0xAA, count: 32).base64EncodedString()
        for _ in 0..<PocketPointerProtocol.maxPairingAttempts {
            session.handleMessage(WireMessage(payload: .pairVerify(.init(clientID: "attacker", proof: badProof))))
        }

        XCTAssertFalse(session.isAuthenticated)
        let sawRateLimit = recorder.messages.contains { msg in
            if case .error(let err) = msg.payload { return err.code == .rateLimited }
            return false
        }
        XCTAssertTrue(sawRateLimit)

        // Start a new pairing request and explicitly deny it on Mac
        recorder.clearMessages()
        session.handleMessage(WireMessage(payload: .pairRequest(.init(
            clientID: "iphone-2",
            clientName: "Guest iPhone",
            clientPublicKey: clientPriv.publicKey.rawRepresentation.base64EncodedString()
        ))))
        session.denyPendingPairing()

        guard case .pairResult(let denied) = recorder.messages.last?.payload else {
            return XCTFail("Expected denied pairResult")
        }
        XCTAssertFalse(denied.approved)
    }

    func testSingleControllerArbitrationPreventsBullyingAndAllowsExplicitTakeOver() throws {
        let store = InMemoryCredentialStore(localDeviceID: "mac-1")
        let ipadSecret = try PairingCrypto.randomBytes(count: 32)
        let iphoneSecret = try PairingCrypto.randomBytes(count: 32)
        try store.savePairedDevice(.init(id: "ipad-1", name: "Test iPad", sharedSecret: ipadSecret))
        try store.savePairedDevice(.init(id: "iphone-1", name: "Test iPhone", sharedSecret: iphoneSecret))

        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)
        let coordinator = ActiveControllerCoordinator()

        final class DisplaceTracker: @unchecked Sendable {
            private let lock = NSLock()
            var displaced = false
            var suppressReconnect = false
            func mark(suppress: Bool) { lock.withLock { displaced = true; suppressReconnect = suppress } }
        }

        let ipadRecorder = MessageRecorder()
        let ipadDisplaced = DisplaceTracker()
        let ipadSession = ClientSessionHandler(
            macID: "mac-1",
            macName: "MacBook Pro",
            transport: .usb,
            credentialStore: store,
            inputRouter: router,
            controllerCoordinator: coordinator,
            send: { ipadRecorder.append($0) },
            onEvent: { _ in },
            onDisplaced: { _, suppress in ipadDisplaced.mark(suppress: suppress) }
        )

        // 1. iPad connects over USB and authenticates
        ipadSession.handleMessage(WireMessage(payload: .hello(.init(clientID: "ipad-1", clientName: "Test iPad", appVersion: "1.0"))))
        guard case .helloAck(let ipadAck) = ipadRecorder.messages.last?.payload else { return XCTFail() }
        let ipadSig = PairingCrypto.authSignature(sharedSecret: ipadSecret, nonce: ipadAck.nonce, clientID: "ipad-1", macID: "mac-1")
        ipadSession.handleMessage(WireMessage(payload: .authRequest(.init(clientID: "ipad-1", signature: ipadSig))))
        XCTAssertTrue(ipadSession.isAuthenticated)

        // 2. iPhone tries background auto-connect (takeOver: false) over Wi-Fi -> MUST be rejected with .controllerBusy!
        let iphoneRecorder = MessageRecorder()
        let iphoneAutoSession = ClientSessionHandler(
            macID: "mac-1",
            macName: "MacBook Pro",
            transport: .wifi,
            credentialStore: store,
            inputRouter: router,
            controllerCoordinator: coordinator,
            send: { iphoneRecorder.append($0) },
            onEvent: { _ in }
        )
        iphoneAutoSession.handleMessage(WireMessage(payload: .hello(.init(clientID: "iphone-1", clientName: "Test iPhone", appVersion: "1.0", takeOver: false))))
        guard case .helloAck(let iphoneAck) = iphoneRecorder.messages.last?.payload else { return XCTFail() }
        let iphoneSig = PairingCrypto.authSignature(sharedSecret: iphoneSecret, nonce: iphoneAck.nonce, clientID: "iphone-1", macID: "mac-1")
        iphoneAutoSession.handleMessage(WireMessage(payload: .authRequest(.init(clientID: "iphone-1", signature: iphoneSig))))

        guard case .authResult(let busyRes) = iphoneRecorder.messages.last?.payload else { return XCTFail() }
        XCTAssertFalse(busyRes.authenticated)
        XCTAssertEqual(busyRes.errorCode, .controllerBusy)
        XCTAssertEqual(busyRes.activeControllerName, "Test iPad")
        XCTAssertFalse(ipadDisplaced.displaced)
        XCTAssertTrue(ipadSession.isAuthenticated)

        // 3. iPhone explicitly takes over (takeOver: true) -> displaces iPad cleanly with suppressReconnect = true!
        iphoneRecorder.clearMessages()
        let iphoneTakeOverSession = ClientSessionHandler(
            macID: "mac-1",
            macName: "MacBook Pro",
            transport: .wifi,
            credentialStore: store,
            inputRouter: router,
            controllerCoordinator: coordinator,
            send: { iphoneRecorder.append($0) },
            onEvent: { _ in }
        )
        iphoneTakeOverSession.handleMessage(WireMessage(payload: .hello(.init(clientID: "iphone-1", clientName: "Test iPhone", appVersion: "1.0", takeOver: true))))
        guard case .helloAck(let takeOverAck) = iphoneRecorder.messages.last?.payload else { return XCTFail() }
        let takeOverSig = PairingCrypto.authSignature(sharedSecret: iphoneSecret, nonce: takeOverAck.nonce, clientID: "iphone-1", macID: "mac-1")
        iphoneTakeOverSession.handleMessage(WireMessage(payload: .authRequest(.init(clientID: "iphone-1", signature: takeOverSig))))

        guard case .authResult(let grantedRes) = iphoneRecorder.messages.last?.payload else { return XCTFail() }
        XCTAssertTrue(grantedRes.authenticated)
        XCTAssertTrue(ipadDisplaced.displaced)
        XCTAssertTrue(ipadDisplaced.suppressReconnect)
        XCTAssertEqual(coordinator.activeController?.clientID, "iphone-1")
    }
}
