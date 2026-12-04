import Foundation
import XCTest
@testable import PocketPointerMac

final class MacHeartbeatAndValidationTests: XCTestCase {
    func testHeartbeatEchoesTimestampAsAck() {
        final class Box: @unchecked Sendable {
            private let lock = NSLock()
            private var _messages: [WireMessage] = []
            var messages: [WireMessage] { lock.withLock { _messages } }
            func append(_ m: WireMessage) { lock.withLock { _messages.append(m) } }
        }

        let box = Box()
        let session = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test Mac",
            credentialStore: InMemoryCredentialStore(localDeviceID: "mac-1"),
            inputRouter: InputCommandRouter(controller: SimulatedInputController()),
            send: { box.append($0) },
            onEvent: { _ in }
        )

        session.handleMessage(WireMessage(payload: .heartbeat(.init(sentAt: 987.654, isAck: false))))

        XCTAssertEqual(box.messages.count, 1)
        XCTAssertEqual(
            box.messages.first?.payload,
            .heartbeat(.init(sentAt: 987.654, isAck: true))
        )
    }

    func testMalformedRawFrameEmitsInvalidMessageError() {
        final class Box: @unchecked Sendable {
            private let lock = NSLock()
            private var _messages: [WireMessage] = []
            var messages: [WireMessage] { lock.withLock { _messages } }
            func append(_ m: WireMessage) { lock.withLock { _messages.append(m) } }
        }

        let box = Box()
        let session = ClientSessionHandler(
            macID: "mac-1",
            macName: "Test Mac",
            credentialStore: InMemoryCredentialStore(localDeviceID: "mac-1"),
            inputRouter: InputCommandRouter(controller: SimulatedInputController()),
            send: { box.append($0) },
            onEvent: { _ in }
        )

        session.handleRawData(Data("not json at all".utf8))
        guard case .error(let payload) = box.messages.first?.payload else {
            return XCTFail("Expected invalidMessage error")
        }
        XCTAssertEqual(payload.code, .invalidMessage)
    }
}
