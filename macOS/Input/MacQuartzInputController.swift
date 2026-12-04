import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics
import Foundation

/// Translates PocketPointer commands into native macOS Quartz (`CGEvent`) mouse, scroll,
/// keyboard, Unicode text, media, and workspace shortcut events.
public final class MacQuartzInputController: InputControlling, @unchecked Sendable {
    private let lock = NSLock()
    private let eventSource: CGEventSource?

    private var _activeModifiers: ModifierFlags = []
    private var _pressedKeys: Set<UInt16> = []
    private var _pressedMouseButtons: Set<MouseButton> = []

    // Click-count state for native double-click and triple-click synthesis.
    private var lastClickTime: TimeInterval = 0
    private var lastClickLocation: CGPoint = .zero
    private var lastClickButton: MouseButton?
    private var currentClickCount: Int64 = 1

    public init() {
        self.eventSource = CGEventSource(stateID: .hidSystemState)
    }

    public var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    public var activeModifiers: ModifierFlags {
        lock.withLock { _activeModifiers }
    }

    public var pressedKeys: Set<UInt16> {
        lock.withLock { _pressedKeys }
    }

    public var pressedMouseButtons: Set<MouseButton> {
        lock.withLock { _pressedMouseButtons }
    }

    // MARK: - Mouse Movement

    public func moveMouse(deltaX: Double, deltaY: Double) {
        guard hasAccessibilityPermission else { return }

        lock.lock()
        let draggedButton = activeDragButtonUnlocked()
        lock.unlock()

        let currentLocation = currentCursorLocation()
        let proposed = CGPoint(x: currentLocation.x + deltaX, y: currentLocation.y + deltaY)
        let target = Self.clampPointToActiveDisplays(proposed)

        let eventType: CGEventType
        let cgButton: CGMouseButton
        switch draggedButton {
        case .left:
            eventType = .leftMouseDragged
            cgButton = .left
        case .right:
            eventType = .rightMouseDragged
            cgButton = .right
        case .middle:
            eventType = .otherMouseDragged
            cgButton = .center
        case nil:
            eventType = .mouseMoved
            cgButton = .left
        }

        guard let event = CGEvent(
            mouseEventSource: eventSource,
            mouseType: eventType,
            mouseCursorPosition: target,
            mouseButton: cgButton
        ) else { return }

        event.setDoubleValueField(.mouseEventDeltaX, value: deltaX)
        event.setDoubleValueField(.mouseEventDeltaY, value: deltaY)
        if draggedButton == .middle {
            event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        }
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Mouse Buttons

    public func handleMouseButton(_ button: MouseButton, action: ButtonAction) {
        guard hasAccessibilityPermission else { return }

        let location = currentCursorLocation()
        switch action {
        case .down:
            let clickCount = lock.withLock { () -> Int64 in
                _pressedMouseButtons.insert(button)
                return nextClickCountUnlocked(button: button, location: location)
            }
            postMouseButtonEvent(button: button, isDown: true, location: location, clickState: clickCount)

        case .up:
            let clickCount = lock.withLock { () -> Int64 in
                _pressedMouseButtons.remove(button)
                return currentClickCount
            }
            postMouseButtonEvent(button: button, isDown: false, location: location, clickState: clickCount)

        case .click:
            let clickCount = lock.withLock { () -> Int64 in
                _pressedMouseButtons.remove(button)
                return nextClickCountUnlocked(button: button, location: location)
            }
            postMouseButtonEvent(button: button, isDown: true, location: location, clickState: clickCount)
            postMouseButtonEvent(button: button, isDown: false, location: location, clickState: clickCount)

        case .doubleClick:
            lock.withLock {
                _pressedMouseButtons.remove(button)
                lastClickButton = button
                lastClickLocation = location
                lastClickTime = ProcessInfo.processInfo.systemUptime
                currentClickCount = 2
            }
            postMouseButtonEvent(button: button, isDown: true, location: location, clickState: 1)
            postMouseButtonEvent(button: button, isDown: false, location: location, clickState: 1)
            postMouseButtonEvent(button: button, isDown: true, location: location, clickState: 2)
            postMouseButtonEvent(button: button, isDown: false, location: location, clickState: 2)
        }
    }

    // MARK: - Scrolling

    public func scroll(deltaX: Double, deltaY: Double, phase: ScrollPhase, isContinuous: Bool) {
        guard hasAccessibilityPermission else { return }
        guard deltaX != 0 || deltaY != 0 else { return }

        let units: CGScrollEventUnit = isContinuous ? .pixel : .line
        let wheel1 = Int32(clamping: Int(deltaY.rounded()))
        let wheel2 = Int32(clamping: Int(deltaX.rounded()))

        guard let event = CGEvent(
            scrollWheelEvent2Source: eventSource,
            units: units,
            wheelCount: 2,
            wheel1: wheel1,
            wheel2: wheel2,
            wheel3: 0
        ) else { return }

        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: deltaY)
        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: deltaX)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: deltaY)
        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: deltaX)
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: isContinuous ? 1 : 0)
        event.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard

    public func handleKeyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags) {
        guard hasAccessibilityPermission else { return }
        guard keyCode <= PocketPointerProtocol.maxKeyCode else { return }

        let isModifierKey = MacKeyCode(rawValue: keyCode)?.isModifier ?? false

        let effectiveModifiers: ModifierFlags = lock.withLock {
            if let macKey = MacKeyCode(rawValue: keyCode), let flag = macKey.modifierFlag {
                if action == .down {
                    _activeModifiers.insert(flag)
                } else {
                    _activeModifiers.remove(flag)
                }
            }
            if action == .down {
                _pressedKeys.insert(keyCode)
            } else {
                _pressedKeys.remove(keyCode)
            }
            return _activeModifiers.union(modifiers)
        }

        let cgFlags = Self.cgEventFlags(from: effectiveModifiers)

        if isModifierKey {
            if let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(keyCode), keyDown: action == .down) {
                event.type = .flagsChanged
                event.flags = cgFlags
                event.post(tap: .cghidEventTap)
            }
            return
        }

        guard let event = CGEvent(
            keyboardEventSource: eventSource,
            virtualKey: CGKeyCode(keyCode),
            keyDown: action == .down
        ) else { return }

        event.flags = cgFlags
        event.post(tap: .cghidEventTap)
    }

    public func insertText(_ text: String) {
        guard hasAccessibilityPermission else { return }
        guard !text.isEmpty else { return }

        // Post Unicode characters in chunks of up to 16 UTF-16 code units (CGEvent limit safe margin).
        let utf16 = Array(text.utf16)
        let chunkSize = 16
        var index = 0

        while index < utf16.count {
            let end = min(index + chunkSize, utf16.count)
            var slice = Array(utf16[index..<end])

            if let down = CGEvent(keyboardEventSource: eventSource, virtualKey: 0, keyDown: true),
               let up = CGEvent(keyboardEventSource: eventSource, virtualKey: 0, keyDown: false) {
                down.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                up.keyboardSetUnicodeString(stringLength: slice.count, unicodeString: &slice)
                down.post(tap: .cghidEventTap)
                up.post(tap: .cghidEventTap)
            }

            index = end
        }
    }

    // MARK: - Media & System Controls

    public func performMediaCommand(_ command: MediaCommand) {
        guard hasAccessibilityPermission else { return }

        // Public IOKit/hidsystem/ev_keymap.h NX_KEYTYPE_* constants.
        let nxKeyType: Int32
        switch command {
        case .volumeUp:       nxKeyType = 0  // NX_KEYTYPE_SOUND_UP
        case .volumeDown:     nxKeyType = 1  // NX_KEYTYPE_SOUND_DOWN
        case .brightnessUp:   nxKeyType = 2  // NX_KEYTYPE_BRIGHTNESS_UP
        case .brightnessDown: nxKeyType = 3  // NX_KEYTYPE_BRIGHTNESS_DOWN
        case .mute:           nxKeyType = 7  // NX_KEYTYPE_MUTE
        case .playPause:      nxKeyType = 16 // NX_KEYTYPE_PLAY
        case .nextTrack:      nxKeyType = 17 // NX_KEYTYPE_NEXT
        case .previousTrack:  nxKeyType = 18 // NX_KEYTYPE_PREVIOUS
        }

        postSystemDefinedKey(nxKeyType: nxKeyType, isDown: true)
        postSystemDefinedKey(nxKeyType: nxKeyType, isDown: false)
    }

    public func performSystemAction(_ action: SystemAction) {
        guard hasAccessibilityPermission else { return }

        switch action {
        case .missionControl:
            postKeyCombo(key: .upArrow, modifiers: [.control], includeFunctionFlag: true)
        case .appExpose:
            postKeyCombo(key: .downArrow, modifiers: [.control], includeFunctionFlag: true)
        case .showDesktop:
            postKeyCombo(key: .f11, modifiers: [], includeFunctionFlag: true)
        case .spotlight:
            postKeyCombo(key: .space, modifiers: [.command])
        case .appSwitcherNext:
            postKeyCombo(key: .tab, modifiers: [.command])
        case .appSwitcherPrevious:
            postKeyCombo(key: .tab, modifiers: [.command, .shift])
        case .spaceLeft:
            postKeyCombo(key: .leftArrow, modifiers: [.control], includeFunctionFlag: true)
        case .spaceRight:
            postKeyCombo(key: .rightArrow, modifiers: [.control], includeFunctionFlag: true)
        case .navigateBack:
            postKeyCombo(key: .leftBracket, modifiers: [.command])
        case .navigateForward:
            postKeyCombo(key: .rightBracket, modifiers: [.command])
        case .zoomIn:
            postKeyCombo(key: .equal, modifiers: [.command])
        case .zoomOut:
            postKeyCombo(key: .minus, modifiers: [.command])
        case .smartZoom:
            postKeyCombo(key: .num0, modifiers: [.command])
        }
    }

    // MARK: - Safeguard: Release All Tracked Inputs

    public func releaseAllInputs() {
        let (keysToRelease, buttonsToRelease, hadModifiers) = lock.withLock { () -> ([UInt16], [MouseButton], Bool) in
            let keys = Array(_pressedKeys)
            let buttons = Array(_pressedMouseButtons)
            let hadMods = !_activeModifiers.isEmpty
            _pressedKeys.removeAll()
            _pressedMouseButtons.removeAll()
            _activeModifiers = []
            return (keys, buttons, hadMods)
        }

        guard hasAccessibilityPermission else { return }

        for keyCode in keysToRelease {
            let isMod = MacKeyCode(rawValue: keyCode)?.isModifier ?? false
            if let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(keyCode), keyDown: false) {
                if isMod {
                    event.type = .flagsChanged
                }
                event.flags = []
                event.post(tap: .cghidEventTap)
            }
        }

        if hadModifiers {
            for modKey in [MacKeyCode.command, .shift, .option, .control] {
                if let event = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(modKey.rawValue), keyDown: false) {
                    event.type = .flagsChanged
                    event.flags = []
                    event.post(tap: .cghidEventTap)
                }
            }
        }

        let location = currentCursorLocation()
        for button in buttonsToRelease {
            postMouseButtonEvent(button: button, isDown: false, location: location, clickState: 1)
        }
    }

    // MARK: - Helpers

    private func activeDragButtonUnlocked() -> MouseButton? {
        if _pressedMouseButtons.contains(.left) { return .left }
        if _pressedMouseButtons.contains(.right) { return .right }
        if _pressedMouseButtons.contains(.middle) { return .middle }
        return nil
    }

    private func currentCursorLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func nextClickCountUnlocked(button: MouseButton, location: CGPoint) -> Int64 {
        let now = ProcessInfo.processInfo.systemUptime
        let maxInterval = NSEvent.doubleClickInterval
        let dx = location.x - lastClickLocation.x
        let dy = location.y - lastClickLocation.y
        let distance = hypot(dx, dy)

        if lastClickButton == button && (now - lastClickTime) <= maxInterval && distance <= 8.0 {
            currentClickCount = min(currentClickCount + 1, 3)
        } else {
            currentClickCount = 1
        }

        lastClickButton = button
        lastClickLocation = location
        lastClickTime = now
        return currentClickCount
    }

    private func postMouseButtonEvent(
        button: MouseButton,
        isDown: Bool,
        location: CGPoint,
        clickState: Int64
    ) {
        let eventType: CGEventType
        let cgButton: CGMouseButton

        switch button {
        case .left:
            eventType = isDown ? .leftMouseDown : .leftMouseUp
            cgButton = .left
        case .right:
            eventType = isDown ? .rightMouseDown : .rightMouseUp
            cgButton = .right
        case .middle:
            eventType = isDown ? .otherMouseDown : .otherMouseUp
            cgButton = .center
        }

        guard let event = CGEvent(
            mouseEventSource: eventSource,
            mouseType: eventType,
            mouseCursorPosition: location,
            mouseButton: cgButton
        ) else { return }

        event.setIntegerValueField(.mouseEventClickState, value: clickState)
        if button == .middle {
            event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        }
        event.post(tap: .cghidEventTap)
    }

    /// Computes exact `CGEventFlags` for macOS symbolic hotkeys.
    /// Arrow-key and Function-key symbolic hotkeys (Spaces, Mission Control, App Exposé, Show Desktop)
    /// require `.maskSecondaryFn` (`0x800000`) to match macOS WindowServer / Dock bindings.
    public static func symbolicHotkeyFlags(
        modifiers: ModifierFlags,
        includeFunctionFlag: Bool
    ) -> CGEventFlags {
        var flags = cgEventFlags(from: modifiers)
        if includeFunctionFlag {
            flags.insert(.maskSecondaryFn)
        }
        return flags
    }

    private func postKeyCombo(
        key: MacKeyCode,
        modifiers: ModifierFlags,
        includeFunctionFlag: Bool = false
    ) {
        let keyFlags = Self.symbolicHotkeyFlags(
            modifiers: modifiers,
            includeFunctionFlag: includeFunctionFlag
        )
        let modifierOnlyFlags = Self.cgEventFlags(from: modifiers)
        let modifierKeys = Self.modifierKeyCodes(for: modifiers)

        // Emit paired flagsChanged events around the shortcut so WindowServer & Dock
        // reliably recognize symbolic hotkeys (e.g., ⌃←, ⌃→, ⌃↑, ⌃↓, F11).
        for modKey in modifierKeys {
            if let modDown = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(modKey.rawValue), keyDown: true) {
                modDown.type = .flagsChanged
                modDown.flags = modifierOnlyFlags
                modDown.post(tap: .cghidEventTap)
            }
        }

        if let down = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(key.rawValue), keyDown: true),
           let up = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(key.rawValue), keyDown: false) {
            down.flags = keyFlags
            up.flags = keyFlags
            down.post(tap: .cghidEventTap)
            if includeFunctionFlag {
                usleep(12_000)
            }
            up.post(tap: .cghidEventTap)
        }

        for modKey in modifierKeys.reversed() {
            if let modUp = CGEvent(keyboardEventSource: eventSource, virtualKey: CGKeyCode(modKey.rawValue), keyDown: false) {
                modUp.type = .flagsChanged
                modUp.flags = []
                modUp.post(tap: .cghidEventTap)
            }
        }
    }

    private static func modifierKeyCodes(for modifiers: ModifierFlags) -> [MacKeyCode] {
        var keys: [MacKeyCode] = []
        if modifiers.contains(.control) { keys.append(.control) }
        if modifiers.contains(.option) { keys.append(.option) }
        if modifiers.contains(.shift) { keys.append(.shift) }
        if modifiers.contains(.command) { keys.append(.command) }
        return keys
    }

    private func postSystemDefinedKey(nxKeyType: Int32, isDown: Bool) {
        let stateFlag: Int = isDown ? 0xA00 : 0xB00
        let data1 = (Int(nxKeyType) << 16) | stateFlag
        let modifierFlags = NSEvent.ModifierFlags(rawValue: UInt(stateFlag))

        guard let nsEvent = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: modifierFlags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: data1,
            data2: -1
        ),
        let cgEvent = nsEvent.cgEvent else {
            return
        }
        cgEvent.post(tap: .cghidEventTap)
    }

    public static func cgEventFlags(from modifiers: ModifierFlags) -> CGEventFlags {
        var flags: CGEventFlags = []
        if modifiers.contains(.shift) { flags.insert(.maskShift) }
        if modifiers.contains(.control) { flags.insert(.maskControl) }
        if modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if modifiers.contains(.command) { flags.insert(.maskCommand) }
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        if modifiers.contains(.capsLock) { flags.insert(.maskAlphaShift) }
        return flags
    }

    /// Clamps a cursor position to the nearest point inside the set of active macOS displays.
    public static func clampPointToActiveDisplays(_ point: CGPoint) -> CGPoint {
        var displayCount: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            let mainBounds = CGDisplayBounds(CGMainDisplayID())
            return clamp(point, to: mainBounds)
        }

        var displays = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        guard CGGetActiveDisplayList(displayCount, &displays, &displayCount) == .success else {
            let mainBounds = CGDisplayBounds(CGMainDisplayID())
            return clamp(point, to: mainBounds)
        }

        let rects = displays.map { CGDisplayBounds($0) }
        if rects.contains(where: { $0.contains(point) }) {
            return point
        }

        // Clamp to whichever display rect is closest to the proposed point.
        var bestPoint = point
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for rect in rects {
            let clamped = clamp(point, to: rect)
            let dist = hypot(clamped.x - point.x, clamped.y - point.y)
            if dist < bestDistance {
                bestDistance = dist
                bestPoint = clamped
            }
        }
        return bestPoint
    }

    private static func clamp(_ point: CGPoint, to rect: CGRect) -> CGPoint {
        let maxX = max(rect.minX, rect.maxX - 1)
        let maxY = max(rect.minY, rect.maxY - 1)
        return CGPoint(
            x: min(max(point.x, rect.minX), maxX),
            y: min(max(point.y, rect.minY), maxY)
        )
    }
}
