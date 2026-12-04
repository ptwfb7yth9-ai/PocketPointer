import CoreGraphics
import Foundation

/// Protocol abstracting macOS system input injection so production uses Quartz `CGEvent`
/// while automated tests use `SimulatedInputController`.
public protocol InputControlling: AnyObject, Sendable {
    var hasAccessibilityPermission: Bool { get }
    var activeModifiers: ModifierFlags { get }
    var pressedKeys: Set<UInt16> { get }
    var pressedMouseButtons: Set<MouseButton> { get }

    func moveMouse(deltaX: Double, deltaY: Double)
    func handleMouseButton(_ button: MouseButton, action: ButtonAction)
    func scroll(deltaX: Double, deltaY: Double, phase: ScrollPhase, isContinuous: Bool)
    func handleKeyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags)
    func insertText(_ text: String)
    func performMediaCommand(_ command: MediaCommand)
    func performSystemAction(_ action: SystemAction)

    /// Releases every tracked key, mouse button, and modifier flag to prevent stuck input on disconnect.
    func releaseAllInputs()
}

/// Recorded input action for deterministic unit testing without posting OS-level CGEvents.
public enum SimulatedInputEvent: Equatable, Sendable {
    case mouseMove(deltaX: Double, deltaY: Double, draggingButtons: Set<MouseButton>)
    case mouseButton(button: MouseButton, action: ButtonAction)
    case scroll(deltaX: Double, deltaY: Double, phase: ScrollPhase, isContinuous: Bool)
    case keyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags)
    case textInput(String)
    case mediaCommand(MediaCommand)
    case systemAction(SystemAction)
    case releaseAll
}

/// Thread-safe simulated input controller for unit tests.
public final class SimulatedInputController: InputControlling, @unchecked Sendable {
    private let lock = NSLock()
    private var _hasAccessibilityPermission: Bool
    private var _activeModifiers: ModifierFlags = []
    private var _pressedKeys: Set<UInt16> = []
    private var _pressedMouseButtons: Set<MouseButton> = []
    private var _events: [SimulatedInputEvent] = []
    private var _cursorPosition: CGPoint

    public init(
        hasAccessibilityPermission: Bool = true,
        initialCursorPosition: CGPoint = CGPoint(x: 500, y: 500)
    ) {
        self._hasAccessibilityPermission = hasAccessibilityPermission
        self._cursorPosition = initialCursorPosition
    }

    public var hasAccessibilityPermission: Bool {
        get { lock.withLock { _hasAccessibilityPermission } }
        set { lock.withLock { _hasAccessibilityPermission = newValue } }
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

    public var events: [SimulatedInputEvent] {
        lock.withLock { _events }
    }

    public var cursorPosition: CGPoint {
        lock.withLock { _cursorPosition }
    }

    public func clearEvents() {
        lock.withLock { _events.removeAll() }
    }

    public func moveMouse(deltaX: Double, deltaY: Double) {
        lock.withLock {
            _cursorPosition.x += deltaX
            _cursorPosition.y += deltaY
            _events.append(.mouseMove(deltaX: deltaX, deltaY: deltaY, draggingButtons: _pressedMouseButtons))
        }
    }

    public func handleMouseButton(_ button: MouseButton, action: ButtonAction) {
        lock.withLock {
            switch action {
            case .down:
                _pressedMouseButtons.insert(button)
            case .up:
                _pressedMouseButtons.remove(button)
            case .click, .doubleClick:
                _pressedMouseButtons.remove(button)
            }
            _events.append(.mouseButton(button: button, action: action))
        }
    }

    public func scroll(deltaX: Double, deltaY: Double, phase: ScrollPhase, isContinuous: Bool) {
        lock.withLock {
            _events.append(.scroll(deltaX: deltaX, deltaY: deltaY, phase: phase, isContinuous: isContinuous))
        }
    }

    public func handleKeyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags) {
        lock.withLock {
            if let macKey = MacKeyCode(rawValue: keyCode), let modFlag = macKey.modifierFlag {
                if action == .down {
                    _activeModifiers.insert(modFlag)
                } else {
                    _activeModifiers.remove(modFlag)
                }
            }
            if action == .down {
                _pressedKeys.insert(keyCode)
            } else {
                _pressedKeys.remove(keyCode)
            }
            let effectiveModifiers = _activeModifiers.union(modifiers)
            _events.append(.keyEvent(keyCode: keyCode, action: action, modifiers: effectiveModifiers))
        }
    }

    public func insertText(_ text: String) {
        lock.withLock {
            _events.append(.textInput(text))
        }
    }

    public func performMediaCommand(_ command: MediaCommand) {
        lock.withLock {
            _events.append(.mediaCommand(command))
        }
    }

    public func performSystemAction(_ action: SystemAction) {
        lock.withLock {
            _events.append(.systemAction(action))
        }
    }

    public func releaseAllInputs() {
        lock.withLock {
            for keyCode in _pressedKeys.sorted() {
                _events.append(.keyEvent(keyCode: keyCode, action: .up, modifiers: []))
            }
            for button in _pressedMouseButtons {
                _events.append(.mouseButton(button: button, action: .up))
            }
            _pressedKeys.removeAll()
            _pressedMouseButtons.removeAll()
            _activeModifiers = []
            _events.append(.releaseAll)
        }
    }
}
