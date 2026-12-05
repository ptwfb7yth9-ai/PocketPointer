import Foundation
import Observation
import SwiftUI

/// Main iOS ViewModel connecting Bonjour discovery, WebSocket client, trackpad gestures,
/// keyboard input, media/system controls, haptics, and persisted settings.
@MainActor
@Observable
public final class PocketPointerViewModel {
    public let settings: AppSettings
    public let browser: MacDiscoveryBrowser
    public let client: PocketPointerClient
    public let haptics: HapticsManager
    public private(set) var keyboard: KeyboardController!

    public var isKeyboardVisible: Bool = false
    public var isControlStripExpanded: Bool = false
    public var isScrollingActive: Bool = false
    public var isLeftButtonHeld: Bool = false
    public var isRightButtonHeld: Bool = false
    public var isMiddleButtonHeld: Bool = false
    public var showMacPickerSheet: Bool = false
    public var showSettingsSheet: Bool = false
    public var gestureFeedbackToast: String?

    private var toastClearTask: Task<Void, Never>?

    public init(
        settings: AppSettings = AppSettings(),
        browser: MacDiscoveryBrowser = MacDiscoveryBrowser(),
        client: PocketPointerClient = PocketPointerClient(),
        haptics: HapticsManager = HapticsManager()
    ) {
        self.settings = settings
        self.browser = browser
        self.client = client
        self.haptics = haptics

        self.keyboard = KeyboardController { [weak self] event in
            guard let self else { return }
            switch event {
            case .keyEvent(let keyCode, let action, let modifiers):
                self.client.sendKeyEvent(keyCode: keyCode, action: action, modifiers: modifiers)
            case .textInput(let text):
                self.client.sendTextInput(text)
            }
        }

        self.client.onTransportDropped = { [weak self] in
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                self?.tryAutoConnect()
            }
        }

        syncClientSettings()
    }

    public func onAppear() {
        syncClientSettings()
        haptics.prepare()
        client.startUSBListener()
        browser.startSearching()
        tryAutoConnect()
    }

    public func onScenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            // Do not steal control automatically if we stepped aside for another device.
            if case .busy = client.connectionState {
                browser.startSearching()
                return
            }
            client.resumeAutomaticConnections()
            browser.startSearching()
            tryAutoConnect()
        case .background:
            releaseAnyHeldButtons()
            keyboard.releaseAllModifiers()
            client.handleAppEnteredBackground()
        default:
            break
        }
    }

    public func syncClientSettings() {
        client.autoReconnectEnabled = settings.autoReconnect
        client.preferredMacID = settings.preferredMacID
        client.connectionTimeoutSeconds = settings.connectionTimeoutSeconds
        keyboard.modifierBehavior = settings.modifierBehavior
    }

    public func tryAutoConnect() {
        syncClientSettings()
        client.attemptAutoConnectIfAppropriate(discoveredMacs: browser.discoveredMacs, browser: browser)
    }

    public func connect(to mac: DiscoveredMac) {
        guard let endpoint = browser.endpoint(for: mac) else { return }
        haptics.selectionTick(enabled: settings.interfaceHapticsEnabled)
        // Explicit user tap in Mac Picker grants intentional takeover if another device is active.
        client.connect(to: mac, endpoint: endpoint, takeOver: true)
        showMacPickerSheet = false
    }

    public func takeOverControl() {
        haptics.selectionTick(enabled: settings.interfaceHapticsEnabled)
        client.takeOverControl()
    }

    public func disconnect() {
        releaseAnyHeldButtons()
        keyboard.releaseAllModifiers()
        haptics.selectionTick(enabled: settings.interfaceHapticsEnabled)
        client.disconnect()
    }

    public func handleHeaderConnectionAction() {
        if client.connectionState.isConnected {
            disconnect()
        } else {
            client.resumeAutomaticConnections()
            showMacPickerSheet = true
        }
    }

    // MARK: - Trackpad Command Handling

    public func handleTrackpadCommands(_ commands: [TrackpadCommand]) {
        for command in commands {
            switch command {
            case .move(let dx, let dy):
                client.sendMouseMove(deltaX: dx, deltaY: dy)

            case .click(let button):
                // While a physical mouse button is held (e.g., dragging to select text), ignore
                // accidental trackpad taps so lifting/re-touching the dragging finger never drops the drag.
                guard !isAnyMouseButtonHeld else { continue }
                client.sendMouseButton(button, action: .click)
                if button == .right {
                    haptics.rightClick(enabled: settings.trackpadHapticsEnabled)
                } else {
                    haptics.tapClick(enabled: settings.trackpadHapticsEnabled)
                }

            case .scroll(let dx, let dy, let phase):
                client.sendScroll(deltaX: dx, deltaY: dy, phase: phase, isContinuous: true)

            case .scrollStateChanged(let active):
                if isScrollingActive != active {
                    isScrollingActive = active
                }

            case .pinch(let zoomIn):
                let action: SystemAction = zoomIn ? .zoomIn : .zoomOut
                client.sendSystemAction(action)
                haptics.gestureTriggered(enabled: settings.trackpadHapticsEnabled)
                showToast(zoomIn ? "Zoom In" : "Zoom Out")

            case .twoFingerDoubleTap:
                let action = settings.twoFingerDoubleTapAction
                client.sendSystemAction(action)
                haptics.gestureTriggered(enabled: settings.trackpadHapticsEnabled)
                showToast(action.displayName)

            case .threeFingerSwipe(let direction):
                let action: SystemAction
                switch direction {
                case .left: action = settings.threeFingerSwipeLeftAction
                case .right: action = settings.threeFingerSwipeRightAction
                case .up: action = settings.threeFingerSwipeUpAction
                case .down: action = settings.threeFingerSwipeDownAction
                }
                client.sendSystemAction(action)
                haptics.gestureTriggered(enabled: settings.trackpadHapticsEnabled)
                showToast(action.displayName)
            }
        }
    }

    // MARK: - Physical Mouse Buttons (supports tap & press-and-hold drag)

    public func mouseButtonDown(_ button: MouseButton) {
        setHeldState(button, held: true)
        client.sendMouseButton(button, action: .down)
        if button == .right {
            haptics.rightClick(enabled: settings.trackpadHapticsEnabled)
        } else {
            haptics.tapClick(enabled: settings.trackpadHapticsEnabled)
        }
    }

    public func mouseButtonUp(_ button: MouseButton) {
        guard isButtonHeld(button) else { return }
        setHeldState(button, held: false)
        client.sendMouseButton(button, action: .up)
    }

    public var isAnyMouseButtonHeld: Bool {
        isLeftButtonHeld || isRightButtonHeld || isMiddleButtonHeld
    }

    public func releaseAnyHeldButtons() {
        if isLeftButtonHeld { mouseButtonUp(.left) }
        if isRightButtonHeld { mouseButtonUp(.right) }
        if isMiddleButtonHeld { mouseButtonUp(.middle) }
    }

    // MARK: - Media & System Actions

    public func triggerMedia(_ command: MediaCommand) {
        client.sendMediaCommand(command)
        haptics.selectionTick(enabled: settings.interfaceHapticsEnabled)
    }

    public func triggerSystemAction(_ action: SystemAction) {
        client.sendSystemAction(action)
        haptics.gestureTriggered(enabled: settings.interfaceHapticsEnabled)
        showToast(action.displayName)
    }

    public func showToast(_ text: String) {
        gestureFeedbackToast = text
        toastClearTask?.cancel()
        toastClearTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                self?.gestureFeedbackToast = nil
            }
        }
    }

    private func isButtonHeld(_ button: MouseButton) -> Bool {
        switch button {
        case .left: return isLeftButtonHeld
        case .right: return isRightButtonHeld
        case .middle: return isMiddleButtonHeld
        }
    }

    private func setHeldState(_ button: MouseButton, held: Bool) {
        switch button {
        case .left: isLeftButtonHeld = held
        case .right: isRightButtonHeld = held
        case .middle: isMiddleButtonHeld = held
        }
    }
}
