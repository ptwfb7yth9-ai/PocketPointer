import Foundation
import Observation

public enum ModifierActivationState: Equatable, Sendable {
    case inactive
    case momentary
    case locked
}

public enum KeyboardInputMode: String, CaseIterable, Identifiable, Sendable {
    case keyEvents
    case textEntry

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .keyEvents: return "Key Mode"
        case .textEntry: return "Text Entry"
        }
    }
}

public enum KeyboardUtilityStrip: String, CaseIterable, Identifiable, Sendable {
    case shortcuts
    case functionKeys
    case navigation

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .shortcuts: return "Shortcuts"
        case .functionKeys: return "F1–F12"
        case .navigation: return "Nav"
        }
    }
}

/// Emitted keyboard wire command for clean dependency injection and unit testing.
public enum KeyboardOutputEvent: Equatable, Sendable {
    case keyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags)
    case textInput(String)
}

/// Pure, testable virtual keyboard controller managing momentary vs. locked modifiers,
/// key-down/key-up pairing, shifted symbol synthesis, and one-tap macOS shortcuts.
@MainActor
@Observable
public final class KeyboardController {
    public var inputMode: KeyboardInputMode = .keyEvents
    public var utilityStrip: KeyboardUtilityStrip = .shortcuts
    public var isSymbolsLayerActive: Bool = false
    public var modifierBehavior: ModifierBehaviorOption = .momentaryWithDoubleTapLock

    public private(set) var modifierStates: [ModifierFlags: ModifierActivationState] = [
        .control: .inactive,
        .option: .inactive,
        .command: .inactive,
        .shift: .inactive
    ]

    private let emit: (KeyboardOutputEvent) -> Void
    private var lastModifierTapTimes: [ModifierFlags: TimeInterval] = [:]
    private let doubleTapLockWindow: TimeInterval = 0.45

    public init(emit: @escaping (KeyboardOutputEvent) -> Void) {
        self.emit = emit
    }

    public var activeModifierFlags: ModifierFlags {
        var flags: ModifierFlags = []
        for (mod, state) in modifierStates where state != .inactive {
            flags.insert(mod)
        }
        return flags
    }

    public var lockedModifierFlags: ModifierFlags {
        var flags: ModifierFlags = []
        for (mod, state) in modifierStates where state == .locked {
            flags.insert(mod)
        }
        return flags
    }

    public func state(for modifier: ModifierFlags) -> ModifierActivationState {
        modifierStates[modifier] ?? .inactive
    }

    /// Handles tapping a modifier key (`⌃`, `⌥`, `⌘`, `⇧`).
    /// - In `.momentaryWithDoubleTapLock`:
    ///   - inactive -> momentary (applies to next key)
    ///   - momentary (tapped again) -> locked (holds modifier down on Mac until unlocked)
    ///   - locked -> inactive (releases modifier on Mac)
    /// - In `.alwaysToggleLock`:
    ///   - inactive <-> locked directly
    @discardableResult
    public func tapModifier(_ modifier: ModifierFlags, now: TimeInterval = ProcessInfo.processInfo.systemUptime) -> ModifierActivationState {
        let current = state(for: modifier)
        let next: ModifierActivationState

        switch modifierBehavior {
        case .alwaysToggleLock:
            next = (current == .locked) ? .inactive : .locked

        case .momentaryWithDoubleTapLock:
            switch current {
            case .inactive:
                next = .momentary
                lastModifierTapTimes[modifier] = now
            case .momentary:
                // Tapping an already-momentary modifier promotes it to locked (or if outside quick window, still intuitive to lock on second tap).
                let lastTap = lastModifierTapTimes[modifier] ?? 0
                if (now - lastTap) <= doubleTapLockWindow {
                    next = .locked
                } else {
                    next = .inactive
                }
            case .locked:
                next = .inactive
            }
        }

        applyModifierState(modifier, from: current, to: next)
        return next
    }

    /// Explicitly locks or unlocks a modifier (e.g. via long-press on a modifier key).
    public func toggleLockModifier(_ modifier: ModifierFlags) {
        let current = state(for: modifier)
        let next: ModifierActivationState = (current == .locked) ? .inactive : .locked
        applyModifierState(modifier, from: current, to: next)
    }

    /// Sends a paired keyDown/keyUp event for a non-modifier key, applying active momentary & locked modifiers.
    public func tapKey(_ keyCode: MacKeyCode, extraModifiers: ModifierFlags = []) {
        let effectiveModifiers = activeModifierFlags.union(extraModifiers)

        emit(.keyEvent(keyCode: keyCode.rawValue, action: .down, modifiers: effectiveModifiers))
        emit(.keyEvent(keyCode: keyCode.rawValue, action: .up, modifiers: effectiveModifiers))

        clearMomentaryModifiers()
    }

    /// Sends a keyDown event (useful for sustained presses or key repeat).
    public func keyDown(_ keyCode: MacKeyCode, extraModifiers: ModifierFlags = []) {
        let effectiveModifiers = activeModifierFlags.union(extraModifiers)
        emit(.keyEvent(keyCode: keyCode.rawValue, action: .down, modifiers: effectiveModifiers))
    }

    /// Sends a matching keyUp event and clears momentary modifiers.
    public func keyUp(_ keyCode: MacKeyCode, extraModifiers: ModifierFlags = []) {
        let effectiveModifiers = activeModifierFlags.union(extraModifiers)
        emit(.keyEvent(keyCode: keyCode.rawValue, action: .up, modifiers: effectiveModifiers))
        clearMomentaryModifiers()
    }

    /// Sends an atomic macOS shortcut combination (e.g., ⌘C, ⌘V, ⌘Tab, ⌘Space, ⌃C, ⌥⌘Esc).
    public func sendShortcut(key: MacKeyCode, modifiers: ModifierFlags) {
        let modKeys = orderedModifierKeyCodes(for: modifiers)
        var held = lockedModifierFlags

        for modKey in modKeys {
            if let flag = modKey.modifierFlag, !held.contains(flag) {
                held.insert(flag)
                emit(.keyEvent(keyCode: modKey.rawValue, action: .down, modifiers: held))
            }
        }

        emit(.keyEvent(keyCode: key.rawValue, action: .down, modifiers: held))
        emit(.keyEvent(keyCode: key.rawValue, action: .up, modifiers: held))

        for modKey in modKeys.reversed() {
            if let flag = modKey.modifierFlag, !lockedModifierFlags.contains(flag) {
                held.remove(flag)
                emit(.keyEvent(keyCode: modKey.rawValue, action: .up, modifiers: held))
            }
        }
    }

    /// Commits text from Text Entry Mode to the Mac without retaining it.
    public func sendCommittedText(_ text: String) {
        guard !text.isEmpty else { return }
        emit(.textInput(text))
    }

    /// Releases every active/locked modifier cleanly (e.g. on disconnect or keyboard dismissal).
    public func releaseAllModifiers() {
        for mod in ModifierFlags.primaryModifiers {
            let current = state(for: mod)
            if current != .inactive {
                applyModifierState(mod, from: current, to: .inactive)
            }
        }
    }

    // MARK: - Private Helpers

    private func applyModifierState(
        _ modifier: ModifierFlags,
        from previous: ModifierActivationState,
        to next: ModifierActivationState
    ) {
        modifierStates[modifier] = next

        guard let keyCode = modifier.keyCode else { return }
        if previous != .locked && next == .locked {
            emit(.keyEvent(keyCode: keyCode.rawValue, action: .down, modifiers: lockedModifierFlags))
        } else if previous == .locked && next != .locked {
            emit(.keyEvent(keyCode: keyCode.rawValue, action: .up, modifiers: lockedModifierFlags))
        }
    }

    private func clearMomentaryModifiers() {
        for mod in ModifierFlags.primaryModifiers where modifierStates[mod] == .momentary {
            modifierStates[mod] = .inactive
        }
    }

    private func orderedModifierKeyCodes(for flags: ModifierFlags) -> [MacKeyCode] {
        var result: [MacKeyCode] = []
        if flags.contains(.control) { result.append(.control) }
        if flags.contains(.option) { result.append(.option) }
        if flags.contains(.shift) { result.append(.shift) }
        if flags.contains(.command) { result.append(.command) }
        return result
    }
}
