import CryptoKit
import Foundation
import Network
import XCTest
@testable import PocketPointerMac

final class LocalWebSocketIntegrationTests: XCTestCase {
    func testRealWebSocketServerPairingInputAndDisconnectSafeguard() throws {
        let store = InMemoryCredentialStore(localDeviceID: "mac-loopback")
        let inputController = SimulatedInputController()
        let router = InputCommandRouter(controller: inputController)

        let serverReady = expectation(description: "Server listening on local port")
        let pairingPromptReady = expectation(description: "Server emitted pairing code")
        let clientAuthenticated = expectation(description: "Server authenticated client")
        let disconnectReleasedInputs = expectation(description: "Server released stuck keys on disconnect")

        final class SharedBox: @unchecked Sendable {
            private let lock = NSLock()
            var port: UInt16?
            var prompt: PendingPairingPrompt?
            var didFulfillReady = false
            var didFulfillPrompt = false
            var didFulfillAuth = false
            var didFulfillDisconnect = false
            func withLock<T>(_ body: (SharedBox) -> T) -> T {
                lock.lock()
                defer { lock.unlock() }
                return body(self)
            }
        }
        let box = SharedBox()

        let server = PocketPointerServer(
            macName: "Integration Test Mac",
            credentialStore: store,
            inputRouter: router,
            onStateChange: { snapshot in
                box.withLock { b in
                    if snapshot.isRunning, let port = snapshot.port, !b.didFulfillReady {
                        b.port = port
                        b.didFulfillReady = true
                        serverReady.fulfill()
                    }
                    if let prompt = snapshot.pendingPairing, !b.didFulfillPrompt {
                        b.prompt = prompt
                        b.didFulfillPrompt = true
                        pairingPromptReady.fulfill()
                    }
                    if snapshot.connectedClientID == "test-iphone", !b.didFulfillAuth {
                        b.didFulfillAuth = true
                        clientAuthenticated.fulfill()
                    }
                    if b.didFulfillAuth && snapshot.connectedClientID == nil && !b.didFulfillDisconnect {
                        b.didFulfillDisconnect = true
                        disconnectReleasedInputs.fulfill()
                    }
                }
            },
            onPairedDevicesChanged: {}
        )
        defer { server.stop() }
        server.start()

        wait(for: [serverReady], timeout: 5.0)
        let port = try XCTUnwrap(box.withLock { $0.port })

        // Connect a real NWConnection WebSocket client to localhost using NWEndpoint.url
        let queue = DispatchQueue(label: "test.ws.client")
        let wsURL = try XCTUnwrap(NetworkConfiguration.makeWebSocketURL(host: "127.0.0.1", port: port))
        let client = NWConnection(to: .url(wsURL), using: NetworkConfiguration.makeWebSocketParameters())
        defer { client.cancel() }

        let connectedExp = expectation(description: "WebSocket connected")
        let challengeExp = expectation(description: "Received pairChallenge")
        let pairResultExp = expectation(description: "Received pairResult")
        let heartbeatAckExp = expectation(description: "Received heartbeat ack")

        final class ClientBox: @unchecked Sendable {
            private let lock = NSLock()
            var challenge: PairChallengePayload?
            var pairApproved = false
            func withLock<T>(_ body: (ClientBox) -> T) -> T {
                lock.lock()
                defer { lock.unlock() }
                return body(self)
            }
        }
        let cbox = ClientBox()

        @Sendable func receiveLoop() {
            client.receiveMessage { content, _, _, error in
                guard error == nil, let data = content, !data.isEmpty,
                      let msg = try? MessageCodec.decode(data) else { return }
                switch msg.payload {
                case .pairChallenge(let challenge):
                    cbox.withLock { $0.challenge = challenge }
                    challengeExp.fulfill()
                case .pairResult(let result):
                    cbox.withLock { $0.pairApproved = result.approved }
                    pairResultExp.fulfill()
                case .heartbeat(let hb) where hb.isAck:
                    heartbeatAckExp.fulfill()
                default:
                    break
                }
                receiveLoop()
            }
        }

        client.stateUpdateHandler = { state in
            if case .ready = state {
                connectedExp.fulfill()
                receiveLoop()
            }
        }
        client.start(queue: queue)
        wait(for: [connectedExp], timeout: 5.0)

        // Start Curve25519 pairing over real WebSocket
        let privKey = PairingCrypto.makeEphemeralKeyPair()
        NetworkConfiguration.send(
            WireMessage(payload: .pairRequest(.init(
                clientID: "test-iphone",
                clientName: "Test iPhone 16 Pro Max",
                clientPublicKey: privKey.publicKey.rawRepresentation.base64EncodedString()
            ))),
            over: client
        )

        wait(for: [pairingPromptReady, challengeExp], timeout: 5.0)
        let prompt = try XCTUnwrap(box.withLock { $0.prompt })
        let challenge = try XCTUnwrap(cbox.withLock { $0.challenge })
        let salt = try XCTUnwrap(Data(base64Encoded: challenge.salt))

        let sharedSecret = try PairingCrypto.deriveSharedSecret(
            privateKey: privKey,
            peerPublicKeyBase64: challenge.serverPublicKey,
            salt: salt
        )
        let proof = PairingCrypto.pairingProof(
            sharedSecret: sharedSecret,
            pairingCode: prompt.code,
            clientID: "test-iphone",
            macID: challenge.macID
        )

        NetworkConfiguration.send(
            WireMessage(payload: .pairVerify(.init(clientID: "test-iphone", proof: proof))),
            over: client
        )

        wait(for: [pairResultExp, clientAuthenticated], timeout: 5.0)
        XCTAssertTrue(cbox.withLock { $0.pairApproved })

        // Send live mouse, scroll, and held keyboard key over WebSocket
        NetworkConfiguration.send(WireMessage(payload: .mouseMove(.init(deltaX: 42, deltaY: -18))), over: client)
        NetworkConfiguration.send(WireMessage(payload: .keyEvent(.init(keyCode: MacKeyCode.command.rawValue, action: .down))), over: client)
        NetworkConfiguration.send(WireMessage(payload: .heartbeat(.init(sentAt: 123.45, isAck: false))), over: client)

        wait(for: [heartbeatAckExp], timeout: 5.0)

        XCTAssertTrue(inputController.events.contains(.mouseMove(deltaX: 42, deltaY: -18, draggingButtons: [])))
        XCTAssertTrue(inputController.activeModifiers.contains(.command))

        // Drop connection abruptly and verify stuck Command key is released!
        client.cancel()
        wait(for: [disconnectReleasedInputs], timeout: 5.0)

        XCTAssertTrue(inputController.activeModifiers.isEmpty)
        XCTAssertTrue(inputController.pressedKeys.isEmpty)
        XCTAssertTrue(inputController.events.contains(.releaseAll))
    }
}
