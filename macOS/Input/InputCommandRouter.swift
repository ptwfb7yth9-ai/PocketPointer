import Foundation

public enum InputDispatchResult: Equatable, Sendable {
    case handled
    case ignoredNonInput
    case deniedAccessibilityMissing
}

/// Dispatches authenticated input payloads to an `InputControlling` implementation.
public final class InputCommandRouter: Sendable {
    public let controller: InputControlling

    public init(controller: InputControlling) {
        self.controller = controller
    }

    @discardableResult
    public func dispatch(_ payload: MessagePayload) -> InputDispatchResult {
        guard payload.requiresAuthentication else {
            return .ignoredNonInput
        }

        guard controller.hasAccessibilityPermission else {
            return .deniedAccessibilityMissing
        }

        switch payload {
        case .mouseMove(let move):
            controller.moveMouse(deltaX: move.deltaX, deltaY: move.deltaY)
        case .mouseButton(let button):
            controller.handleMouseButton(button.button, action: button.action)
        case .scroll(let scroll):
            controller.scroll(
                deltaX: scroll.deltaX,
                deltaY: scroll.deltaY,
                phase: scroll.phase,
                isContinuous: scroll.isContinuous
            )
        case .keyEvent(let key):
            controller.handleKeyEvent(
                keyCode: key.keyCode,
                action: key.action,
                modifiers: key.modifiers
            )
        case .textInput(let text):
            controller.insertText(text.text)
        case .mediaControl(let media):
            controller.performMediaCommand(media.command)
        case .systemAction(let system):
            controller.performSystemAction(system.action)
        default:
            return .ignoredNonInput
        }

        return .handled
    }

    public func handleDisconnection() {
        controller.releaseAllInputs()
    }
}
