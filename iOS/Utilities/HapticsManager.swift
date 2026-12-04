import UIKit

/// Centralized haptic feedback coordinator using native UIKit feedback generators.
@MainActor
public final class HapticsManager {
    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private let selection = UISelectionFeedbackGenerator()
    private let notification = UINotificationFeedbackGenerator()

    public init() {}

    public func prepare() {
        lightImpact.prepare()
        mediumImpact.prepare()
        selection.prepare()
    }

    public func tapClick(enabled: Bool) {
        guard enabled else { return }
        lightImpact.impactOccurred(intensity: 0.7)
    }

    public func rightClick(enabled: Bool) {
        guard enabled else { return }
        mediumImpact.impactOccurred(intensity: 0.85)
    }

    public func gestureTriggered(enabled: Bool) {
        guard enabled else { return }
        rigidImpact.impactOccurred(intensity: 0.75)
    }

    public func keyPress(enabled: Bool) {
        guard enabled else { return }
        lightImpact.impactOccurred(intensity: 0.55)
    }

    public func modifierLock(enabled: Bool) {
        guard enabled else { return }
        mediumImpact.impactOccurred(intensity: 0.9)
    }

    public func selectionTick(enabled: Bool) {
        guard enabled else { return }
        selection.selectionChanged()
    }

    public func notifySuccess(enabled: Bool) {
        guard enabled else { return }
        notification.notificationOccurred(.success)
    }

    public func notifyError(enabled: Bool) {
        guard enabled else { return }
        notification.notificationOccurred(.error)
    }
}
