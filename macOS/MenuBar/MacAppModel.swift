import AppKit
import Foundation
import Observation
import ServiceManagement

/// Root observable state coordinator for PocketPointer Mac.
@MainActor
@Observable
public final class MacAppModel {
    public let permissionManager: AccessibilityPermissionManager
    public private(set) var serverSnapshot = PocketPointerServer.Snapshot()
    public private(set) var usbSnapshot = USBMuxBridge.Snapshot()
    public private(set) var pairedDevices: [PairedDeviceRecord] = []

    public var connectedClientName: String? {
        usbSnapshot.connectedClientName ?? serverSnapshot.connectedClientName
    }

    public var activeTransport: ConnectionTransport? {
        if usbSnapshot.connectedClientName != nil { return .usb }
        if serverSnapshot.connectedClientName != nil { return .wifi }
        return nil
    }

    public var activePendingPairing: PendingPairingPrompt? {
        usbSnapshot.pendingPairing ?? serverSnapshot.pendingPairing
    }
    public var launchAtLogin: Bool = false {
        didSet {
            guard launchAtLogin != oldValue else { return }
            updateLaunchAtLogin(enabled: launchAtLogin)
        }
    }
    public private(set) var launchAtLoginError: String?

    private let credentialStore: CredentialStoring
    private let inputController: InputControlling
    private let inputRouter: InputCommandRouter
    private let controllerCoordinator = ActiveControllerCoordinator()
    private var server: PocketPointerServer!
    private var usbBridge: USBMuxBridge!

    public init(
        credentialStore: CredentialStoring = KeychainCredentialStore(service: "com.pocketpointer.mac.credentials"),
        inputController: InputControlling = MacQuartzInputController()
    ) {
        self.credentialStore = credentialStore
        self.inputController = inputController
        self.inputRouter = InputCommandRouter(controller: inputController)
        self.permissionManager = AccessibilityPermissionManager()
        self.pairedDevices = credentialStore.loadPairedDevices()
        self.launchAtLogin = SMAppService.mainApp.status == .enabled

        self.server = PocketPointerServer(
            credentialStore: credentialStore,
            inputRouter: inputRouter,
            controllerCoordinator: controllerCoordinator,
            onStateChange: { [weak self] snapshot in
                Task { @MainActor [weak self] in
                    self?.handleServerSnapshot(snapshot)
                }
            },
            onPairedDevicesChanged: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.reloadPairedDevices()
                }
            }
        )

        self.usbBridge = USBMuxBridge(
            credentialStore: credentialStore,
            inputRouter: inputRouter,
            controllerCoordinator: controllerCoordinator,
            onStateChange: { [weak self] snapshot in
                Task { @MainActor [weak self] in
                    self?.handleUSBSnapshot(snapshot)
                }
            },
            onPairedDevicesChanged: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.reloadPairedDevices()
                }
            }
        )

        self.permissionManager.onStatusChanged = { [weak self] granted in
            self?.server.notifyAccessibilityStatusChanged(granted)
            self?.usbBridge.notifyAccessibilityStatusChanged(granted)
        }

        // Start server automatically on launch unless running inside XCTest host.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil {
            startServer()
        }
    }

    public func startServer() {
        server.start()
        usbBridge.start()
    }

    public func stopServer() {
        server.stop()
        usbBridge.stop()
    }

    public func toggleServer() {
        if serverSnapshot.isRunning {
            stopServer()
        } else {
            startServer()
        }
    }

    public func disconnectClient() {
        server.disconnectActiveClient()
        usbBridge.disconnectActiveClient()
    }

    public func denyPendingPairing() {
        server.denyPendingPairing()
        usbBridge.denyPendingPairing()
    }

    public func revokePairedDevice(_ device: PairedDeviceRecord) {
        server.revokePairedDevice(id: device.id)
        usbBridge.revokePairedDevice(id: device.id)
    }

    public func reloadPairedDevices() {
        pairedDevices = credentialStore.loadPairedDevices()
            .sorted { $0.lastConnectedAt > $1.lastConnectedAt }
    }

    public func prepareForTermination() {
        server.stop()
        usbBridge.stop()
        inputController.releaseAllInputs()
    }

    private func handleServerSnapshot(_ snapshot: PocketPointerServer.Snapshot) {
        let hadPairing = activePendingPairing != nil
        serverSnapshot = snapshot

        if !hadPairing, activePendingPairing != nil {
            NotificationCenter.default.post(name: .pocketPointerOpenPairingWindow, object: nil)
        }
    }

    private func handleUSBSnapshot(_ snapshot: USBMuxBridge.Snapshot) {
        let hadPairing = activePendingPairing != nil
        usbSnapshot = snapshot

        if !hadPairing, activePendingPairing != nil {
            NotificationCenter.default.post(name: .pocketPointerOpenPairingWindow, object: nil)
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Launch at Login requires running the built app from /Applications. (\(error.localizedDescription))"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

extension Notification.Name {
    static let pocketPointerOpenPairingWindow = Notification.Name("pocketPointerOpenPairingWindow")
}
