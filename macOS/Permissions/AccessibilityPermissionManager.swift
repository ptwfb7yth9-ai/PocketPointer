import AppKit
@preconcurrency import ApplicationServices
import Foundation
import Observation

/// Tracks macOS Accessibility permission required to synthesize system-wide CGEvent input.
@MainActor
@Observable
public final class AccessibilityPermissionManager {
    public private(set) var isGranted: Bool
    public var onStatusChanged: ((Bool) -> Void)?

    nonisolated(unsafe) private var pollTimer: Timer?

    public init() {
        self.isGranted = AXIsProcessTrusted()
        startMonitoring()
    }

    deinit {
        pollTimer?.invalidate()
    }

    @discardableResult
    public func refreshStatus() -> Bool {
        let current = AXIsProcessTrusted()
        if current != isGranted {
            isGranted = current
            onStatusChanged?(current)
        }
        return current
    }

    /// Triggers the native macOS Accessibility permission prompt if not yet granted.
    public func requestPermissionPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        if trusted != isGranted {
            isGranted = trusted
            onStatusChanged?(trusted)
        }
    }

    /// Opens System Settings directly to Privacy & Security -> Accessibility.
    public func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    public func startMonitoring() {
        pollTimer?.invalidate()
        // Poll lightly every 1.5s so the UI updates automatically as soon as the user enables the toggle.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshStatus()
            }
        }
    }

    public func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
    }
}
