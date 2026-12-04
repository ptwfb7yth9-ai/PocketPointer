import XCTest
@testable import PocketPointeriOS

@MainActor
final class KeyboardControllerTests: XCTestCase {
    func testMomentaryModifierAppliesToSingleKeyThenClears() {
        var emitted: [KeyboardOutputEvent] = []
        let kb = KeyboardController { emitted.append($0) }
        kb.modifierBehavior = .momentaryWithDoubleTapLock

        let state = kb.tapModifier(.command, now: 10.0)
        XCTAssertEqual(state, .momentary)
        XCTAssertEqual(kb.activeModifierFlags, [.command])

        kb.tapKey(.c)
        XCTAssertEqual(emitted, [
            .keyEvent(keyCode: MacKeyCode.c.rawValue, action: .down, modifiers: [.command]),
            .keyEvent(keyCode: MacKeyCode.c.rawValue, action: .up, modifiers: [.command])
        ])
        XCTAssertEqual(kb.state(for: .command), .inactive)
        XCTAssertTrue(kb.activeModifierFlags.isEmpty)
    }

    func testDoubleTapLocksModifierAndPersistsAcrossMultipleKeys() {
        var emitted: [KeyboardOutputEvent] = []
        let kb = KeyboardController { emitted.append($0) }
        kb.modifierBehavior = .momentaryWithDoubleTapLock

        _ = kb.tapModifier(.command, now: 10.0)
        let lockedState = kb.tapModifier(.command, now: 10.2)
        XCTAssertEqual(lockedState, .locked)
        XCTAssertEqual(emitted.last, .keyEvent(keyCode: MacKeyCode.command.rawValue, action: .down, modifiers: [.command]))

        kb.tapKey(.tab)
        kb.tapKey(.tab)
        XCTAssertEqual(kb.state(for: .command), .locked, "Locked modifier must stay active across key taps")

        let releasedState = kb.tapModifier(.command, now: 12.0)
        XCTAssertEqual(releasedState, .inactive)
        XCTAssertEqual(emitted.last, .keyEvent(keyCode: MacKeyCode.command.rawValue, action: .up, modifiers: []))
    }

    func testMultiModifierCombinationAndReleaseAll() {
        var emitted: [KeyboardOutputEvent] = []
        let kb = KeyboardController { emitted.append($0) }

        kb.toggleLockModifier(.option)
        kb.toggleLockModifier(.command)
        kb.tapKey(.escape)

        XCTAssertTrue(emitted.contains(.keyEvent(
            keyCode: MacKeyCode.escape.rawValue,
            action: .down,
            modifiers: [.option, .command]
        )))
        XCTAssertTrue(emitted.contains(.keyEvent(
            keyCode: MacKeyCode.escape.rawValue,
            action: .up,
            modifiers: [.option, .command]
        )))

        kb.releaseAllModifiers()
        XCTAssertTrue(kb.activeModifierFlags.isEmpty)
        XCTAssertTrue(emitted.contains(.keyEvent(keyCode: MacKeyCode.option.rawValue, action: .up, modifiers: [.command])) ||
                      emitted.contains(.keyEvent(keyCode: MacKeyCode.option.rawValue, action: .up, modifiers: [])))
    }

    func testAtomicShortcutSendsOrderedDownAndUpEvents() {
        var emitted: [KeyboardOutputEvent] = []
        let kb = KeyboardController { emitted.append($0) }

        kb.sendShortcut(key: .space, modifiers: [.command])

        XCTAssertEqual(emitted, [
            .keyEvent(keyCode: MacKeyCode.command.rawValue, action: .down, modifiers: [.command]),
            .keyEvent(keyCode: MacKeyCode.space.rawValue, action: .down, modifiers: [.command]),
            .keyEvent(keyCode: MacKeyCode.space.rawValue, action: .up, modifiers: [.command]),
            .keyEvent(keyCode: MacKeyCode.command.rawValue, action: .up, modifiers: [])
        ])
    }

    func testTextEntryModeCommitsTextAndIgnoresEmpty() {
        var emitted: [KeyboardOutputEvent] = []
        let kb = KeyboardController { emitted.append($0) }

        kb.sendCommittedText("")
        XCTAssertTrue(emitted.isEmpty)

        kb.sendCommittedText("Hello from iPhone 16 Pro Max!")
        XCTAssertEqual(emitted, [.textInput("Hello from iPhone 16 Pro Max!")])
    }

    func testItalianKeyboardLayoutIncludesAccentedKeysAndSymbols() {
        let numbers = KeyboardLayoutCatalog.numberRow(for: .italian)
        let letters = KeyboardLayoutCatalog.letterRows(for: .italian)
        let symbols = KeyboardLayoutCatalog.symbolRows(for: .italian)

        XCTAssertTrue(numbers.contains { $0.label == "ì" && $0.keyCode == .equal })
        XCTAssertTrue(letters[0].contains { $0.label == "è" && $0.shiftedLabel == "é" && $0.keyCode == .leftBracket })
        XCTAssertTrue(letters[1].contains { $0.label == "ò" && $0.keyCode == .semicolon })
        XCTAssertTrue(letters[1].contains { $0.label == "à" && $0.keyCode == .quote })
        XCTAssertTrue(letters[2].contains { $0.label == "ù" && $0.keyCode == .backslash })
        XCTAssertTrue(symbols[2].contains { $0.label == "@" && $0.extraModifiers == .option })
        XCTAssertTrue(symbols[2].contains { $0.label == "<" && $0.keyCode == .isoSection })
    }
}
