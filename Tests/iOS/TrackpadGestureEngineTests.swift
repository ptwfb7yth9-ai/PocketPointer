import XCTest
@testable import PocketPointeriOS

final class TrackpadGestureEngineTests: XCTestCase {
    func testSingleFingerTapProducesLeftClick() {
        let engine = TrackpadGestureEngine()

        XCTAssertTrue(engine.process(touches: [.init(id: 1, x: 100, y: 100)], timestamp: 1.0).isEmpty)
        let release = engine.process(touches: [], timestamp: 1.12)

        XCTAssertEqual(release, [.click(.left)])
    }

    func testTapToClickDisabledSuppressesOneFingerTap() {
        var config = TrackpadGestureConfiguration()
        config.tapToClick = false
        let engine = TrackpadGestureEngine(configuration: config)

        _ = engine.process(touches: [.init(id: 1, x: 100, y: 100)], timestamp: 1.0)
        let release = engine.process(touches: [], timestamp: 1.10)

        XCTAssertTrue(release.isEmpty)
    }

    func testOneFingerDragMovesCursorAndDoesNotClickOnRelease() {
        let config = TrackpadGestureConfiguration(trackingSensitivity: 1.0, accelerationMode: .off)
        let engine = TrackpadGestureEngine(configuration: config)

        _ = engine.process(touches: [.init(id: 1, x: 100, y: 100)], timestamp: 1.0)
        let move1 = engine.process(touches: [.init(id: 1, x: 120, y: 110)], timestamp: 1.016)
        let move2 = engine.process(touches: [.init(id: 1, x: 130, y: 115)], timestamp: 1.032)
        let release = engine.process(touches: [], timestamp: 1.05)

        XCTAssertEqual(move1, [.move(deltaX: 20, deltaY: 10)])
        XCTAssertEqual(move2, [.move(deltaX: 10, deltaY: 5)])
        XCTAssertTrue(release.isEmpty)
    }

    func testNaturalAccelerationIncreasesGainAtHigherSpeed() {
        let config = TrackpadGestureConfiguration(trackingSensitivity: 1.0, accelerationMode: .natural)
        let engine = TrackpadGestureEngine(configuration: config)

        let slow = engine.scaledPointerDelta(dx: 2, dy: 0, dt: 0.016)
        let fast = engine.scaledPointerDelta(dx: 40, dy: 0, dt: 0.016)

        XCTAssertGreaterThan(fast.x / 40.0, slow.x / 2.0)
    }

    func testTwoFingerTapProducesRightClickAndDoubleTapProducesSmartAction() {
        let engine = TrackpadGestureEngine()

        // First two-finger tap -> right click
        _ = engine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 150, y: 100)], timestamp: 1.0)
        let first = engine.process(touches: [], timestamp: 1.1)
        XCTAssertEqual(first, [.click(.right)])

        // Second two-finger tap quickly after -> smart action
        _ = engine.process(touches: [.init(id: 3, x: 100, y: 100), .init(id: 4, x: 150, y: 100)], timestamp: 1.2)
        let second = engine.process(touches: [], timestamp: 1.28)
        XCTAssertEqual(second, [.twoFingerDoubleTap])
    }

    func testTwoFingerScrollPreventsAccidentalClickWhenOneFingerLiftsFirst() {
        let config = TrackpadGestureConfiguration(scrollSensitivity: 1.0, naturalScrolling: true)
        let engine = TrackpadGestureEngine(configuration: config)

        _ = engine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 150, y: 100)], timestamp: 1.0)
        let scrollBegan = engine.process(touches: [.init(id: 1, x: 100, y: 120), .init(id: 2, x: 150, y: 120)], timestamp: 1.02)
        XCTAssertTrue(scrollBegan.contains(.scrollStateChanged(isScrolling: true)))
        XCTAssertTrue(scrollBegan.contains(where: {
            if case .scroll(_, let dy, .began) = $0 { return dy > 0 }
            return false
        }))

        // Lift finger 2 while finger 1 remains briefly, then move finger 1 slightly and lift it
        let partialLift = engine.process(touches: [.init(id: 1, x: 100, y: 122)], timestamp: 1.04)
        XCTAssertTrue(partialLift.contains(.scrollStateChanged(isScrolling: false)))
        XCTAssertFalse(partialLift.contains(.click(.left)))

        let trailingMove = engine.process(touches: [.init(id: 1, x: 115, y: 125)], timestamp: 1.06)
        XCTAssertTrue(trailingMove.isEmpty, "Trailing single finger after scroll must not jump cursor")

        let finalLift = engine.process(touches: [], timestamp: 1.08)
        XCTAssertTrue(finalLift.isEmpty, "Lifting trailing finger after scroll must not trigger accidental click")
    }

    func testClassicScrollingFlipsScrollSign() {
        let naturalEngine = TrackpadGestureEngine(configuration: .init(scrollSensitivity: 1.0, naturalScrolling: true))
        let classicEngine = TrackpadGestureEngine(configuration: .init(scrollSensitivity: 1.0, naturalScrolling: false))

        _ = naturalEngine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 140, y: 100)], timestamp: 1.0)
        let natCmds = naturalEngine.process(touches: [.init(id: 1, x: 100, y: 120), .init(id: 2, x: 140, y: 120)], timestamp: 1.02)

        _ = classicEngine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 140, y: 100)], timestamp: 1.0)
        let clsCmds = classicEngine.process(touches: [.init(id: 1, x: 100, y: 120), .init(id: 2, x: 140, y: 120)], timestamp: 1.02)

        guard case .scroll(_, let natY, _) = natCmds.last,
              case .scroll(_, let clsY, _) = clsCmds.last else {
            return XCTFail("Expected scroll commands")
        }
        XCTAssertEqual(natY, -clsY, accuracy: 0.001)
    }

    func testTwoFingerPinchZoomsInAndOut() {
        let engine = TrackpadGestureEngine()

        _ = engine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 160, y: 100)], timestamp: 1.0)
        // Spread fingers apart by 60pt total
        let zoomIn = engine.process(touches: [.init(id: 1, x: 70, y: 100), .init(id: 2, x: 190, y: 100)], timestamp: 1.04)
        XCTAssertEqual(zoomIn, [.pinch(zoomIn: true)])

        // Pinch back together by 60pt total
        let zoomOut = engine.process(touches: [.init(id: 1, x: 100, y: 100), .init(id: 2, x: 160, y: 100)], timestamp: 1.08)
        XCTAssertEqual(zoomOut, [.pinch(zoomIn: false)])
    }

    func testThreeFingerSwipesAllDirections() {
        let engine = TrackpadGestureEngine()

        func runSwipe(dx: Double, dy: Double) -> [TrackpadCommand] {
            _ = engine.process(touches: [
                .init(id: 1, x: 100, y: 200),
                .init(id: 2, x: 140, y: 200),
                .init(id: 3, x: 180, y: 200)
            ], timestamp: 1.0)
            let cmds = engine.process(touches: [
                .init(id: 1, x: 100 + dx, y: 200 + dy),
                .init(id: 2, x: 140 + dx, y: 200 + dy),
                .init(id: 3, x: 180 + dx, y: 200 + dy)
            ], timestamp: 1.05)
            _ = engine.process(touches: [], timestamp: 1.1)
            return cmds
        }

        XCTAssertEqual(runSwipe(dx: 0, dy: -70), [.threeFingerSwipe(.up)])
        XCTAssertEqual(runSwipe(dx: 0, dy: 70), [.threeFingerSwipe(.down)])
        XCTAssertEqual(runSwipe(dx: -70, dy: 0), [.threeFingerSwipe(.left)])
        XCTAssertEqual(runSwipe(dx: 70, dy: 0), [.threeFingerSwipe(.right)])
    }

    func testReconnectionPolicyBackoffAndStateTransitions() {
        var policy = ReconnectionPolicy(baseDelay: 1.0, maxDelay: 8.0, maxAttempts: 5)
        XCTAssertEqual(policy.nextDelay(), 1.0)
        XCTAssertEqual(policy.nextDelay(), 2.0)
        XCTAssertEqual(policy.nextDelay(), 4.0)
        XCTAssertEqual(policy.nextDelay(), 8.0)
        XCTAssertEqual(policy.nextDelay(), 8.0)
        XCTAssertNil(policy.nextDelay())

        policy.reset()
        XCTAssertEqual(policy.nextDelay(), 1.0)

        var state: ConnectionState = .disconnected
        state = ConnectionStateReducer.reduce(state: state, event: .startSearching)
        XCTAssertEqual(state, .searching)
        state = ConnectionStateReducer.reduce(state: state, event: .beginConnecting(macName: "MBP"))
        XCTAssertEqual(state, .connecting(macName: "MBP"))
        state = ConnectionStateReducer.reduce(state: state, event: .pairingRequired(macName: "MBP"))
        XCTAssertEqual(state, .awaitingPairing(macName: "MBP"))
        state = ConnectionStateReducer.reduce(state: state, event: .authenticated(macName: "MBP"))
        XCTAssertEqual(state, .connected(macName: "MBP"))
        state = ConnectionStateReducer.reduce(state: state, event: .connectionDropped(macName: "MBP", reason: "Timeout"))
        XCTAssertEqual(state, .connectionLost(macName: "MBP", reason: "Timeout"))
        state = ConnectionStateReducer.reduce(state: state, event: .userDisconnected)
        XCTAssertEqual(state, .disconnected)
    }
}
