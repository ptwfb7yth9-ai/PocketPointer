import Foundation
import Observation
import SwiftUI

public enum TrackingAccelerationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case natural
    case precision

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: return "Linear (Off)"
        case .natural: return "Natural"
        case .precision: return "Precision"
        }
    }

    public var detail: String {
        switch self {
        case .off: return "Constant 1:1 cursor scaling regardless of finger speed."
        case .natural: return "Apple-style acceleration: accurate slow moves, fast wide sweeps."
        case .precision: return "Extra fine control for small targets and UI details."
        }
    }
}

public enum KeyboardLayoutOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case qwerty
    case italian
    case azerty
    case qwertz

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .qwerty: return "QWERTY (US)"
        case .italian: return "Italiano (IT)"
        case .azerty: return "AZERTY (FR)"
        case .qwertz: return "QWERTZ (DE)"
        }
    }
}

public enum ModifierBehaviorOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case momentaryWithDoubleTapLock
    case alwaysToggleLock

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .momentaryWithDoubleTapLock: return "One-Shot + Double-Tap Lock"
        case .alwaysToggleLock: return "Always Toggle Lock"
        }
    }
}

public enum AppAppearanceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case dark
    case light
    case system

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dark: return "Dark"
        case .light: return "Light"
        case .system: return "System"
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .dark: return .dark
        case .light: return .light
        case .system: return nil
        }
    }
}

public enum TrackpadDensityStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case comfortable
    case compact

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .comfortable: return "Comfortable"
        case .compact: return "Compact"
        }
    }
}

public enum ScrollStripSide: String, Codable, CaseIterable, Identifiable, Sendable {
    case left
    case right

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        }
    }
}

/// Persisted iOS settings backed by UserDefaults (no cloud sync, no telemetry).
@MainActor
@Observable
public final class AppSettings {
    private let defaults: UserDefaults

    // MARK: - Trackpad
    public var trackingSensitivity: Double { didSet { defaults.set(trackingSensitivity, forKey: Keys.trackingSensitivity) } }
    public var accelerationMode: TrackingAccelerationMode { didSet { defaults.set(accelerationMode.rawValue, forKey: Keys.accelerationMode) } }
    public var scrollSensitivity: Double { didSet { defaults.set(scrollSensitivity, forKey: Keys.scrollSensitivity) } }
    public var naturalScrolling: Bool { didSet { defaults.set(naturalScrolling, forKey: Keys.naturalScrolling) } }
    public var tapToClick: Bool { didSet { defaults.set(tapToClick, forKey: Keys.tapToClick) } }
    public var trackpadHapticsEnabled: Bool { didSet { defaults.set(trackpadHapticsEnabled, forKey: Keys.trackpadHapticsEnabled) } }
    public var showMiddleClickButton: Bool { didSet { defaults.set(showMiddleClickButton, forKey: Keys.showMiddleClickButton) } }

    // MARK: - One-Finger Scroll Bar
    public var oneFingerScrollBarEnabled: Bool { didSet { defaults.set(oneFingerScrollBarEnabled, forKey: Keys.oneFingerScrollBarEnabled) } }
    public var oneFingerScrollBarSide: ScrollStripSide { didSet { defaults.set(oneFingerScrollBarSide.rawValue, forKey: Keys.oneFingerScrollBarSide) } }
    public var oneFingerScrollSensitivity: Double { didSet { defaults.set(oneFingerScrollSensitivity, forKey: Keys.oneFingerScrollSensitivity) } }

    // MARK: - Advanced Gesture Mappings
    public var pinchToZoomEnabled: Bool { didSet { defaults.set(pinchToZoomEnabled, forKey: Keys.pinchToZoomEnabled) } }
    public var twoFingerDoubleTapEnabled: Bool { didSet { defaults.set(twoFingerDoubleTapEnabled, forKey: Keys.twoFingerDoubleTapEnabled) } }
    public var twoFingerDoubleTapAction: SystemAction { didSet { defaults.set(twoFingerDoubleTapAction.rawValue, forKey: Keys.twoFingerDoubleTapAction) } }
    public var threeFingerSwipeLeftAction: SystemAction { didSet { defaults.set(threeFingerSwipeLeftAction.rawValue, forKey: Keys.threeFingerSwipeLeftAction) } }
    public var threeFingerSwipeRightAction: SystemAction { didSet { defaults.set(threeFingerSwipeRightAction.rawValue, forKey: Keys.threeFingerSwipeRightAction) } }
    public var threeFingerSwipeUpAction: SystemAction { didSet { defaults.set(threeFingerSwipeUpAction.rawValue, forKey: Keys.threeFingerSwipeUpAction) } }
    public var threeFingerSwipeDownAction: SystemAction { didSet { defaults.set(threeFingerSwipeDownAction.rawValue, forKey: Keys.threeFingerSwipeDownAction) } }

    // MARK: - Keyboard
    public var keyboardLayout: KeyboardLayoutOption { didSet { defaults.set(keyboardLayout.rawValue, forKey: Keys.keyboardLayout) } }
    public var keyRepeatEnabled: Bool { didSet { defaults.set(keyRepeatEnabled, forKey: Keys.keyRepeatEnabled) } }
    public var modifierBehavior: ModifierBehaviorOption { didSet { defaults.set(modifierBehavior.rawValue, forKey: Keys.modifierBehavior) } }
    public var keyboardHapticsEnabled: Bool { didSet { defaults.set(keyboardHapticsEnabled, forKey: Keys.keyboardHapticsEnabled) } }

    // MARK: - Connection
    public var autoReconnect: Bool { didSet { defaults.set(autoReconnect, forKey: Keys.autoReconnect) } }
    public var preferredMacID: String? { didSet { defaults.set(preferredMacID, forKey: Keys.preferredMacID) } }
    public var connectionTimeoutSeconds: Double { didSet { defaults.set(connectionTimeoutSeconds, forKey: Keys.connectionTimeoutSeconds) } }

    // MARK: - Appearance
    public var appearanceMode: AppAppearanceMode { didSet { defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode) } }
    public var interfaceHapticsEnabled: Bool { didSet { defaults.set(interfaceHapticsEnabled, forKey: Keys.interfaceHapticsEnabled) } }
    public var trackpadStyle: TrackpadDensityStyle { didSet { defaults.set(trackpadStyle.rawValue, forKey: Keys.trackpadStyle) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.trackingSensitivity = defaults.object(forKey: Keys.trackingSensitivity) as? Double ?? 1.35
        self.accelerationMode = (defaults.string(forKey: Keys.accelerationMode)).flatMap(TrackingAccelerationMode.init(rawValue:)) ?? .natural
        self.scrollSensitivity = defaults.object(forKey: Keys.scrollSensitivity) as? Double ?? 1.2
        self.naturalScrolling = defaults.object(forKey: Keys.naturalScrolling) as? Bool ?? true
        self.tapToClick = defaults.object(forKey: Keys.tapToClick) as? Bool ?? true
        self.trackpadHapticsEnabled = defaults.object(forKey: Keys.trackpadHapticsEnabled) as? Bool ?? true
        self.showMiddleClickButton = defaults.object(forKey: Keys.showMiddleClickButton) as? Bool ?? false

        self.oneFingerScrollBarEnabled = defaults.object(forKey: Keys.oneFingerScrollBarEnabled) as? Bool ?? false
        self.oneFingerScrollBarSide = (defaults.string(forKey: Keys.oneFingerScrollBarSide)).flatMap(ScrollStripSide.init(rawValue:)) ?? .right
        self.oneFingerScrollSensitivity = defaults.object(forKey: Keys.oneFingerScrollSensitivity) as? Double ?? 1.2

        self.pinchToZoomEnabled = defaults.object(forKey: Keys.pinchToZoomEnabled) as? Bool ?? true
        self.twoFingerDoubleTapEnabled = defaults.object(forKey: Keys.twoFingerDoubleTapEnabled) as? Bool ?? true
        self.twoFingerDoubleTapAction = (defaults.string(forKey: Keys.twoFingerDoubleTapAction)).flatMap(SystemAction.init(rawValue:)) ?? .smartZoom
        self.threeFingerSwipeLeftAction = (defaults.string(forKey: Keys.threeFingerSwipeLeftAction)).flatMap(SystemAction.init(rawValue:)) ?? .navigateBack
        self.threeFingerSwipeRightAction = (defaults.string(forKey: Keys.threeFingerSwipeRightAction)).flatMap(SystemAction.init(rawValue:)) ?? .navigateForward
        self.threeFingerSwipeUpAction = (defaults.string(forKey: Keys.threeFingerSwipeUpAction)).flatMap(SystemAction.init(rawValue:)) ?? .missionControl
        self.threeFingerSwipeDownAction = (defaults.string(forKey: Keys.threeFingerSwipeDownAction)).flatMap(SystemAction.init(rawValue:)) ?? .appExpose

        self.keyboardLayout = (defaults.string(forKey: Keys.keyboardLayout)).flatMap(KeyboardLayoutOption.init(rawValue:)) ?? .qwerty
        self.keyRepeatEnabled = defaults.object(forKey: Keys.keyRepeatEnabled) as? Bool ?? true
        self.modifierBehavior = (defaults.string(forKey: Keys.modifierBehavior)).flatMap(ModifierBehaviorOption.init(rawValue:)) ?? .momentaryWithDoubleTapLock
        self.keyboardHapticsEnabled = defaults.object(forKey: Keys.keyboardHapticsEnabled) as? Bool ?? true

        self.autoReconnect = defaults.object(forKey: Keys.autoReconnect) as? Bool ?? true
        self.preferredMacID = defaults.string(forKey: Keys.preferredMacID)
        self.connectionTimeoutSeconds = defaults.object(forKey: Keys.connectionTimeoutSeconds) as? Double ?? PocketPointerProtocol.defaultConnectionTimeoutSeconds

        self.appearanceMode = (defaults.string(forKey: Keys.appearanceMode)).flatMap(AppAppearanceMode.init(rawValue:)) ?? .dark
        self.interfaceHapticsEnabled = defaults.object(forKey: Keys.interfaceHapticsEnabled) as? Bool ?? true
        self.trackpadStyle = (defaults.string(forKey: Keys.trackpadStyle)).flatMap(TrackpadDensityStyle.init(rawValue:)) ?? .comfortable
    }

    public var gestureConfiguration: TrackpadGestureConfiguration {
        TrackpadGestureConfiguration(
            trackingSensitivity: trackingSensitivity,
            accelerationMode: accelerationMode,
            scrollSensitivity: scrollSensitivity,
            naturalScrolling: naturalScrolling,
            tapToClick: tapToClick,
            pinchToZoomEnabled: pinchToZoomEnabled,
            twoFingerDoubleTapEnabled: twoFingerDoubleTapEnabled
        )
    }

    public func resetTrackpadDefaults() {
        trackingSensitivity = 1.35
        accelerationMode = .natural
        scrollSensitivity = 1.2
        naturalScrolling = true
        tapToClick = true
        trackpadHapticsEnabled = true
        showMiddleClickButton = false
        oneFingerScrollBarEnabled = false
        oneFingerScrollBarSide = .right
        oneFingerScrollSensitivity = 1.2
        pinchToZoomEnabled = true
        twoFingerDoubleTapEnabled = true
        twoFingerDoubleTapAction = .smartZoom
        threeFingerSwipeLeftAction = .navigateBack
        threeFingerSwipeRightAction = .navigateForward
        threeFingerSwipeUpAction = .missionControl
        threeFingerSwipeDownAction = .appExpose
    }

    private enum Keys {
        static let trackingSensitivity = "pp.trackpad.sensitivity"
        static let accelerationMode = "pp.trackpad.accelerationMode"
        static let scrollSensitivity = "pp.trackpad.scrollSensitivity"
        static let naturalScrolling = "pp.trackpad.naturalScrolling"
        static let tapToClick = "pp.trackpad.tapToClick"
        static let trackpadHapticsEnabled = "pp.trackpad.haptics"
        static let showMiddleClickButton = "pp.trackpad.middleClick"
        static let oneFingerScrollBarEnabled = "pp.scrollBar.enabled"
        static let oneFingerScrollBarSide = "pp.scrollBar.side"
        static let oneFingerScrollSensitivity = "pp.scrollBar.sensitivity"
        static let pinchToZoomEnabled = "pp.gestures.pinchZoom"
        static let twoFingerDoubleTapEnabled = "pp.gestures.twoFingerDoubleTapEnabled"
        static let twoFingerDoubleTapAction = "pp.gestures.twoFingerDoubleTapAction"
        static let threeFingerSwipeLeftAction = "pp.gestures.threeFingerLeft"
        static let threeFingerSwipeRightAction = "pp.gestures.threeFingerRight"
        static let threeFingerSwipeUpAction = "pp.gestures.threeFingerUp"
        static let threeFingerSwipeDownAction = "pp.gestures.threeFingerDown"
        static let keyboardLayout = "pp.keyboard.layout"
        static let keyRepeatEnabled = "pp.keyboard.keyRepeat"
        static let modifierBehavior = "pp.keyboard.modifierBehavior"
        static let keyboardHapticsEnabled = "pp.keyboard.haptics"
        static let autoReconnect = "pp.connection.autoReconnect"
        static let preferredMacID = "pp.connection.preferredMacID"
        static let connectionTimeoutSeconds = "pp.connection.timeout"
        static let appearanceMode = "pp.appearance.mode"
        static let interfaceHapticsEnabled = "pp.appearance.haptics"
        static let trackpadStyle = "pp.appearance.trackpadStyle"
    }
}
