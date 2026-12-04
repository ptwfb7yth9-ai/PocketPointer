import XCTest
@testable import PocketPointerMac

final class MacInputControllerTests: XCTestCase {
    func testMouseMoveAndDragTracking() {
        let controller = SimulatedInputController(initialCursorPosition: CGPoint(x: 100, y: 200))
        let router = InputCommandRouter(controller: controller)

        XCTAssertEqual(router.dispatch(.mouseMove(.init(deltaX: 15, deltaY: -10))), .handled)
        XCTAssertEqual(controller.cursorPosition, CGPoint(x: 115, y: 190))

        // Press left button, drag, then release
        XCTAssertEqual(router.dispatch(.mouseButton(.init(button: .left, action: .down))), .handled)
        XCTAssertTrue(controller.pressedMouseButtons.contains(.left))

        XCTAssertEqual(router.dispatch(.mouseMove(.init(deltaX: 20, deltaY: 5))), .handled)
        XCTAssertEqual(controller.events.last, .mouseMove(deltaX: 20, deltaY: 5, draggingButtons: [.left]))

        XCTAssertEqual(router.dispatch(.mouseButton(.init(button: .left, action: .up))), .handled)
        XCTAssertTrue(controller.pressedMouseButtons.isEmpty)
    }

    func testScrollAndMediaAndSystemActionDispatch() {
        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)

        XCTAssertEqual(
            router.dispatch(.scroll(.init(deltaX: -4, deltaY: 22, phase: .changed, isContinuous: true))),
            .handled
        )
        XCTAssertEqual(router.dispatch(.mediaControl(.init(command: .playPause))), .handled)
        XCTAssertEqual(router.dispatch(.systemAction(.init(action: .missionControl))), .handled)
        XCTAssertEqual(router.dispatch(.textInput(.init(text: "Hello Mac!"))), .handled)

        XCTAssertEqual(controller.events, [
            .scroll(deltaX: -4, deltaY: 22, phase: .changed, isContinuous: true),
            .mediaCommand(.playPause),
            .systemAction(.missionControl),
            .textInput("Hello Mac!")
        ])
    }

    func testKeyboardModifierCombinationHandling() {
        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)

        // Hold Command, press C, release C, release Command
        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.command.rawValue, action: .down)))
        XCTAssertTrue(controller.activeModifiers.contains(.command))

        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.c.rawValue, action: .down, modifiers: [.command])))
        XCTAssertTrue(controller.pressedKeys.contains(MacKeyCode.c.rawValue))

        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.c.rawValue, action: .up, modifiers: [.command])))
        XCTAssertFalse(controller.pressedKeys.contains(MacKeyCode.c.rawValue))

        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.command.rawValue, action: .up)))
        XCTAssertTrue(controller.activeModifiers.isEmpty)
    }

    func testDisconnectReleasesAllStuckKeysButtonsAndModifiers() {
        let controller = SimulatedInputController()
        let router = InputCommandRouter(controller: controller)

        // Simulate held Command + Shift + Tab + Left Mouse Button when Wi-Fi drops
        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.command.rawValue, action: .down)))
        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.shift.rawValue, action: .down)))
        router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.tab.rawValue, action: .down, modifiers: [.command, .shift])))
        router.dispatch(.mouseButton(.init(button: .left, action: .down)))

        XCTAssertFalse(controller.pressedKeys.isEmpty)
        XCTAssertFalse(controller.activeModifiers.isEmpty)
        XCTAssertFalse(controller.pressedMouseButtons.isEmpty)

        controller.clearEvents()
        router.handleDisconnection()

        XCTAssertTrue(controller.pressedKeys.isEmpty)
        XCTAssertTrue(controller.activeModifiers.isEmpty)
        XCTAssertTrue(controller.pressedMouseButtons.isEmpty)
        XCTAssertTrue(controller.events.contains(.mouseButton(button: .left, action: .up)))
        XCTAssertTrue(controller.events.contains(.keyEvent(keyCode: MacKeyCode.command.rawValue, action: .up, modifiers: [])))
        XCTAssertTrue(controller.events.contains(.keyEvent(keyCode: MacKeyCode.tab.rawValue, action: .up, modifiers: [])))
        XCTAssertEqual(controller.events.last, .releaseAll)
    }

    func testBlocksInputWhenAccessibilityPermissionIsMissing() {
        let controller = SimulatedInputController(hasAccessibilityPermission: false)
        let router = InputCommandRouter(controller: controller)

        XCTAssertEqual(
            router.dispatch(.mouseMove(.init(deltaX: 10, deltaY: 10))),
            .deniedAccessibilityMissing
        )
        XCTAssertEqual(
            router.dispatch(.keyEvent(.init(keyCode: MacKeyCode.a.rawValue, action: .down))),
            .deniedAccessibilityMissing
        )
        XCTAssertTrue(controller.events.isEmpty)
    }

    func testCGEventFlagConversion() {
        let flags = MacQuartzInputController.cgEventFlags(from: [.command, .option, .shift, .control])
        XCTAssertTrue(flags.contains(.maskCommand))
        XCTAssertTrue(flags.contains(.maskAlternate))
        XCTAssertTrue(flags.contains(.maskShift))
        XCTAssertTrue(flags.contains(.maskControl))
    }

    func testSymbolicHotkeyFlagsMatchMacOSWindowServerMasks() {
        // Spaces / Mission Control / App Exposé: Control + SecondaryFn (0x840000)
        let spaceFlags = MacQuartzInputController.symbolicHotkeyFlags(
            modifiers: [.control],
            includeFunctionFlag: true
        )
        XCTAssertEqual(spaceFlags.rawValue, CGEventFlags.maskControl.rawValue | CGEventFlags.maskSecondaryFn.rawValue)

        // Show Desktop (F11): SecondaryFn (0x800000)
        let desktopFlags = MacQuartzInputController.symbolicHotkeyFlags(
            modifiers: [],
            includeFunctionFlag: true
        )
        XCTAssertEqual(desktopFlags.rawValue, CGEventFlags.maskSecondaryFn.rawValue)

        // Spotlight / App Switcher: Command only (0x100000)
        let spotlightFlags = MacQuartzInputController.symbolicHotkeyFlags(
            modifiers: [.command],
            includeFunctionFlag: false
        )
        XCTAssertEqual(spotlightFlags.rawValue, CGEventFlags.maskCommand.rawValue)
    }
}
