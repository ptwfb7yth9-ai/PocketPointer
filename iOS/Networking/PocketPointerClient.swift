import CryptoKit
import Foundation
import Network
import Observation
import UIKit

/// Active pairing challenge context awaiting 6-digit code entry on iPhone.
public struct ActivePairingChallenge: Equatable, Sendable {
    public let macID: String
    public let macName: String
    public let expiresAt: Date
    public var errorMessage: String?
}

/// Manages WebSocket connectivity, Bonjour-resolved endpoints, Curve25519 pairing,
/// HMAC-SHA256 authentication, heartbeat latency tracking, and automatic reconnection.
@MainActor
@Observable
public final class PocketPointerClient {
    public private(set) var connectionState: ConnectionState = .disconnected
    public private(set) var activeTransport: ConnectionTransport?
    public private(set) var connectedMacID: String?
    public private(set) var latencyMs: Double?
    public private(set) var macAccessibilityGranted: Bool = true
    public private(set) var lastError: String?
    public private(set) var activePairingChallenge: ActivePairingChallenge?
    public private(set) var pairedMacs: [PairedDeviceRecord] = []

    public var autoReconnectEnabled: Bool = true
    public var connectionTimeoutSeconds: TimeInterval = PocketPointerProtocol.defaultConnectionTimeoutSeconds
    public var preferredMacID: String?
    public var onTransportDropped: (() -> Void)?

    private let credentialStore: CredentialStoring
    private let clientID: String
    private let clientName: String
    private let networkQueue = DispatchQueue(label: "com.pocketpointer.ios.network", qos: .userInteractive)
    private var connection: NWConnection?
    private var isUSBConnection: Bool = false
    private var usbDecoder = LengthPrefixedFrameDecoder()
    private var usbServer: USBLocalServer?
    private var currentTargetMac: DiscoveredMac?
    private var currentEndpoint: NWEndpoint?
    private var userInitiatedDisconnect: Bool = false
    private var pendingTakeOver: Bool = false

    // Pairing ephemeral state
    private var ephemeralPrivateKey: Curve25519.KeyAgreement.PrivateKey?
    private var derivedPairingSecret: Data?
    private var pendingPairingMacID: String?
    private var pendingPairingMacName: String?

    // Heartbeat, timeout, and reconnection
    private var heartbeatTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var lastServerActivity: Date = Date()
    private var reconnectionPolicy = ReconnectionPolicy()
    private var mouseCoalescer: MouseDeltaCoalescer!

    public init(
        credentialStore: CredentialStoring = KeychainCredentialStore(service: "com.pocketpointer.ios.credentials"),
        clientName: String = UIDevice.current.name
    ) {
        self.credentialStore = credentialStore
        self.clientID = credentialStore.loadOrCreateLocalDeviceID()
        self.clientName = clientName
        self.pairedMacs = credentialStore.loadPairedDevices()

        self.mouseCoalescer = MouseDeltaCoalescer(flushIntervalMs: 4) { [weak self] dx, dy in
            Task { @MainActor [weak self] in
                self?.sendImmediate(.mouseMove(MouseMovePayload(deltaX: dx, deltaY: dy)))
            }
        }

        self.usbServer = USBLocalServer { [weak self] usbConnection in
            Task { @MainActor [weak self] in
                self?.acceptIncomingUSBConnection(usbConnection)
            }
        }
    }

    public func startUSBListener() {
        usbServer?.start()
    }

    public func restartUSBListener() {
        usbServer?.restart()
    }

    public func stopUSBListener() {
        usbServer?.stop()
    }

    /// Cleanly tears down an active USB tunnel when entering background/lock screen so the Mac
    /// does not retain a half-open socket and reconnects immediately on wake.
    public func handleAppEnteredBackground() {
        stopUSBListener()
        if isUSBConnection {
            if connectionState.isConnected {
                sendImmediate(.disconnect(DisconnectPayload(reason: "Device locked or backgrounded")))
            }
            teardownConnection(emitState: false)
            activeTransport = nil
            latencyMs = nil
            connectionState = .disconnected
        }
    }

    // MARK: - Connection Management

    public func connect(to mac: DiscoveredMac, endpoint: NWEndpoint, takeOver: Bool = false) {
        reconnectTask?.cancel()
        reconnectTask = nil
        userInitiatedDisconnect = false
        pendingTakeOver = takeOver
        lastError = nil
        activePairingChallenge = nil
        currentTargetMac = mac
        currentEndpoint = endpoint

        teardownConnection(emitState: false)
        connectionState = ConnectionStateReducer.reduce(
            state: connectionState,
            event: .beginConnecting(macName: mac.displayName)
        )

        // NWProtocolWebSocket requires an `NWEndpoint.url(ws://...)` endpoint on the client side.
        if let wsURL = mac.webSocketURL {
            openWebSocket(url: wsURL, mac: mac)
        } else if case .url(let wsURL) = endpoint {
            openWebSocket(url: wsURL, mac: mac)
        } else {
            resolveEndpointThenOpenWebSocket(endpoint: endpoint, mac: mac)
        }
    }

    /// Explicitly takes over control of the Mac from another currently connected device.
    public func takeOverControl() {
        userInitiatedDisconnect = false
        pendingTakeOver = true
        lastError = nil
        restartUSBListener()

        if let mac = currentTargetMac, let endpoint = currentEndpoint {
            connect(to: mac, endpoint: endpoint, takeOver: true)
        } else {
            connectionState = .connecting(macName: currentTargetMac?.displayName ?? "Mac")
        }
    }

    /// Connects directly to a Mac by hostname/IP and port (useful on networks that block Bonjour multicast).
    public func connectDirect(host: String, port: UInt16) {
        guard let wsURL = NetworkConfiguration.makeWebSocketURL(host: host, port: port) else {
            lastError = "Invalid host or port."
            return
        }
        let manualMac = DiscoveredMac(
            id: "\(host):\(port)",
            serviceName: host,
            displayName: host,
            host: host,
            port: port
        )
        connect(to: manualMac, endpoint: .url(wsURL), takeOver: true)
    }

    private func openWebSocket(url: URL, mac: DiscoveredMac) {
        isUSBConnection = false
        activeTransport = nil
        let params = NetworkConfiguration.makeWebSocketParameters()
        let newConnection = NWConnection(to: .url(url), using: params)
        self.connection = newConnection

        newConnection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.handleConnectionState(state, mac: mac, connection: newConnection)
            }
        }

        newConnection.start(queue: networkQueue)
    }

    private func acceptIncomingUSBConnection(_ usbConnection: NWConnection) {
        // Respect explicit user disconnect until user reconnects or foregrounds app.
        if userInitiatedDisconnect {
            usbConnection.cancel()
            return
        }

        // If already connected over USB, reject redundant probe.
        if isUSBConnection, connectionState.isConnected {
            usbConnection.cancel()
            return
        }

        // Gracefully switch from Wi-Fi (or disconnected) to direct USB tunnel!
        reconnectTask?.cancel()
        reconnectTask = nil
        lastError = nil
        activePairingChallenge = nil

        if let existing = connection, !isUSBConnection, connectionState.isConnected {
            NetworkConfiguration.send(
                WireMessage(payload: .disconnect(DisconnectPayload(reason: "Switched to USB"))),
                over: existing
            )
        }
        teardownConnection(emitState: false)

        let usbMac = DiscoveredMac(
            id: "usb-mac",
            serviceName: "Mac (USB)",
            displayName: "Mac (USB)"
        )
        currentTargetMac = usbMac
        currentEndpoint = nil
        isUSBConnection = true
        usbDecoder.reset()
        self.connection = usbConnection
        connectionState = ConnectionStateReducer.reduce(
            state: connectionState,
            event: .beginConnecting(macName: "Mac (USB)")
        )

        usbConnection.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.handleConnectionState(state, mac: usbMac, connection: usbConnection)
            }
        }

        usbConnection.start(queue: networkQueue)
    }

    private func resolveEndpointThenOpenWebSocket(endpoint: NWEndpoint, mac: DiscoveredMac) {
        let params = NWParameters.tcp
        if let ipOptions = params.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ipOptions.version = .v4
        }
        let probe = NWConnection(to: endpoint, using: params)
        probe.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                let resolved = probe.currentPath?.remoteEndpoint
                probe.stateUpdateHandler = nil
                probe.cancel()

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if case .hostPort(let host, let port) = resolved,
                       let wsURL = NetworkConfiguration.makeWebSocketURL(host: "\(host)", port: port.rawValue) {
                        self.openWebSocket(url: wsURL, mac: mac)
                    } else {
                        self.handleUnexpectedDisconnect(
                            macName: mac.displayName,
                            reason: "Unable to resolve Mac network address."
                        )
                    }
                }
            case .failed(let error):
                probe.stateUpdateHandler = nil
                probe.cancel()
                Task { @MainActor [weak self] in
                    self?.handleUnexpectedDisconnect(macName: mac.displayName, reason: error.localizedDescription)
                }
            default:
                break
            }
        }
        probe.start(queue: networkQueue)
    }

    public func disconnect() {
        userInitiatedDisconnect = true
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectionPolicy.reset()
        mouseCoalescer.flush()
        mouseCoalescer.reset()

        if connectionState.isConnected {
            sendImmediate(.disconnect(DisconnectPayload(reason: "User disconnected")))
        }

        teardownConnection(emitState: false)
        connectionState = ConnectionStateReducer.reduce(state: connectionState, event: .userDisconnected)
        activeTransport = nil
        connectedMacID = nil
        latencyMs = nil
        activePairingChallenge = nil
    }

    public func resumeAutomaticConnections() {
        userInitiatedDisconnect = false
        restartUSBListener()
    }

    public func attemptAutoConnectIfAppropriate(discoveredMacs: [DiscoveredMac], browser: MacDiscoveryBrowser) {
        guard autoReconnectEnabled, !userInitiatedDisconnect else { return }
        switch connectionState {
        case .disconnected, .searching, .connectionLost:
            break
        case .connecting, .awaitingPairing, .connected, .busy:
            return
        }

        let candidate: DiscoveredMac?
        if let preferredID = preferredMacID,
           let match = discoveredMacs.first(where: { $0.id == preferredID || $0.macID == preferredID }) {
            candidate = match
        } else {
            let pairedIDs = Set(pairedMacs.map(\.id))
            candidate = discoveredMacs.first { mac in
                pairedIDs.contains(mac.id) || (mac.macID.map { pairedIDs.contains($0) } ?? false)
            }
        }

        if let mac = candidate, let endpoint = browser.endpoint(for: mac) {
            connect(to: mac, endpoint: endpoint)
        }
    }

    // MARK: - Pairing

    public func submitPairingCode(_ code: String) {
        let normalized = code.filter(\.isNumber)
        guard normalized.count == PocketPointerProtocol.pairingCodeLength else {
            activePairingChallenge?.errorMessage = "Enter the 6-digit code shown on your Mac."
            return
        }
        guard let secret = derivedPairingSecret,
              let macID = pendingPairingMacID else {
            activePairingChallenge?.errorMessage = "Pairing session expired. Please reconnect."
            return
        }

        activePairingChallenge?.errorMessage = nil
        let proof = PairingCrypto.pairingProof(
            sharedSecret: secret,
            pairingCode: normalized,
            clientID: clientID,
            macID: macID
        )
        sendImmediate(.pairVerify(PairVerifyPayload(clientID: clientID, proof: proof)))
    }

    public func cancelPairing() {
        activePairingChallenge = nil
        ephemeralPrivateKey = nil
        derivedPairingSecret = nil
        disconnect()
    }

    public func forgetPairedMac(id: String) {
        try? credentialStore.removePairedDevice(id: id)
        pairedMacs = credentialStore.loadPairedDevices()
        if preferredMacID == id {
            preferredMacID = nil
        }
        if connectedMacID == id {
            disconnect()
        }
    }

    public func forgetAllPairedMacs() {
        try? credentialStore.removeAllPairedDevices()
        pairedMacs = []
        preferredMacID = nil
        disconnect()
    }

    // MARK: - Sending Input Events

    public func sendMouseMove(deltaX: Double, deltaY: Double) {
        guard connectionState.isConnected else { return }
        mouseCoalescer.enqueue(deltaX: deltaX, deltaY: deltaY)
    }

    public func sendMouseButton(_ button: MouseButton, action: ButtonAction) {
        guard connectionState.isConnected else { return }
        mouseCoalescer.flush()
        sendImmediate(.mouseButton(MouseButtonPayload(button: button, action: action)))
    }

    public func sendScroll(deltaX: Double, deltaY: Double, phase: ScrollPhase, isContinuous: Bool = true) {
        guard connectionState.isConnected else { return }
        sendImmediate(.scroll(ScrollPayload(
            deltaX: deltaX,
            deltaY: deltaY,
            phase: phase,
            isContinuous: isContinuous
        )))
    }

    public func sendKeyEvent(keyCode: UInt16, action: KeyAction, modifiers: ModifierFlags = []) {
        guard connectionState.isConnected else { return }
        sendImmediate(.keyEvent(KeyEventPayload(keyCode: keyCode, action: action, modifiers: modifiers)))
    }

    public func sendTextInput(_ text: String) {
        guard connectionState.isConnected, !text.isEmpty else { return }
        sendImmediate(.textInput(TextInputPayload(text: text)))
    }

    public func sendMediaCommand(_ command: MediaCommand) {
        guard connectionState.isConnected else { return }
        sendImmediate(.mediaControl(MediaControlPayload(command: command)))
    }

    public func sendSystemAction(_ action: SystemAction) {
        guard connectionState.isConnected else { return }
        sendImmediate(.systemAction(SystemActionPayload(action: action)))
    }

    // MARK: - Internal Networking

    private func handleConnectionState(
        _ state: NWConnection.State,
        mac: DiscoveredMac,
        connection: NWConnection
    ) {
        guard self.connection === connection else { return }

        switch state {
        case .ready:
            lastServerActivity = Date()
            if isUSBConnection {
                receiveUSBLoop(on: connection)
            } else {
                receiveLoop(on: connection)
            }
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            let shouldTakeOver = pendingTakeOver
            pendingTakeOver = false
            sendImmediate(.hello(HelloPayload(
                clientID: clientID,
                clientName: clientName,
                appVersion: version,
                takeOver: shouldTakeOver
            )))

        case .failed(let error):
            handleUnexpectedDisconnect(macName: mac.displayName, reason: error.localizedDescription)

        case .waiting(let error):
            lastError = "Network waiting: \(error.localizedDescription)"

        case .cancelled:
            break

        default:
            break
        }
    }

    private func receiveLoop(on connection: NWConnection) {
        connection.receiveMessage { [weak self] content, context, _, error in
            Task { @MainActor [weak self] in
                guard let self, self.connection === connection else { return }

                if let error {
                    let name = self.currentTargetMac?.displayName ?? "Mac"
                    self.handleUnexpectedDisconnect(macName: name, reason: error.localizedDescription)
                    return
                }

                if let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                    as? NWProtocolWebSocket.Metadata,
                   metadata.opcode == .close {
                    let name = self.currentTargetMac?.displayName ?? "Mac"
                    self.handleUnexpectedDisconnect(macName: name, reason: "Mac closed the connection")
                    return
                }

                if let data = content, !data.isEmpty {
                    self.lastServerActivity = Date()
                    self.handleReceivedData(data)
                }

                if self.connection === connection {
                    self.receiveLoop(on: connection)
                }
            }
        }
    }

    private func receiveUSBLoop(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] content, _, isComplete, error in
            Task { @MainActor [weak self] in
                guard let self, self.connection === connection else { return }

                if let error {
                    let name = self.currentTargetMac?.displayName ?? "Mac"
                    self.handleUnexpectedDisconnect(macName: name, reason: error.localizedDescription)
                    return
                }

                if let chunk = content, !chunk.isEmpty {
                    self.lastServerActivity = Date()
                    do {
                        let frames = try self.usbDecoder.append(chunk)
                        for frame in frames {
                            self.handleReceivedData(frame)
                        }
                    } catch {
                        let name = self.currentTargetMac?.displayName ?? "Mac"
                        self.handleUnexpectedDisconnect(macName: name, reason: "USB framing error")
                        return
                    }
                }

                if isComplete {
                    let name = self.currentTargetMac?.displayName ?? "Mac"
                    self.handleUnexpectedDisconnect(macName: name, reason: "USB cable disconnected")
                    return
                }

                if self.connection === connection {
                    self.receiveUSBLoop(on: connection)
                }
            }
        }
    }

    private func handleReceivedData(_ data: Data) {
        do {
            let message = try MessageCodec.decode(data)
            handleMessage(message)
        } catch {
            lastError = "Protocol error: \(error.localizedDescription)"
        }
    }

    private func handleMessage(_ message: WireMessage) {
        switch message.payload {
        case .helloAck(let ack):
            macAccessibilityGranted = ack.accessibilityGranted
            if !ack.requiresPairing,
               let record = credentialStore.loadPairedDevices().first(where: { $0.id == ack.macID }) {
                let sig = PairingCrypto.authSignature(
                    sharedSecret: record.sharedSecret,
                    nonce: ack.nonce,
                    clientID: clientID,
                    macID: ack.macID
                )
                sendImmediate(.authRequest(AuthRequestPayload(clientID: clientID, signature: sig)))
            } else {
                startPairingHandshake(macName: ack.macName)
            }

        case .pairChallenge(let challenge):
            guard let privKey = ephemeralPrivateKey,
                  let salt = Data(base64Encoded: challenge.salt),
                  let derived = try? PairingCrypto.deriveSharedSecret(
                    privateKey: privKey,
                    peerPublicKeyBase64: challenge.serverPublicKey,
                    salt: salt
                  ) else {
                lastError = "Failed to establish encrypted pairing key."
                disconnect()
                return
            }
            derivedPairingSecret = derived
            pendingPairingMacID = challenge.macID
            pendingPairingMacName = challenge.macName
            connectionState = ConnectionStateReducer.reduce(
                state: connectionState,
                event: .pairingRequired(macName: challenge.macName)
            )
            activePairingChallenge = ActivePairingChallenge(
                macID: challenge.macID,
                macName: challenge.macName,
                expiresAt: Date().addingTimeInterval(TimeInterval(challenge.expiresInSeconds)),
                errorMessage: nil
            )

        case .pairResult(let result):
            macAccessibilityGranted = result.accessibilityGranted
            if result.approved, let secret = derivedPairingSecret {
                let record = PairedDeviceRecord(
                    id: result.macID,
                    name: result.macName,
                    sharedSecret: secret
                )
                try? credentialStore.savePairedDevice(record)
                pairedMacs = credentialStore.loadPairedDevices()
                preferredMacID = result.macID
                connectedMacID = result.macID
                activePairingChallenge = nil
                ephemeralPrivateKey = nil
                derivedPairingSecret = nil
                reconnectionPolicy.reset()
                activeTransport = isUSBConnection ? .usb : .wifi
                connectionState = ConnectionStateReducer.reduce(
                    state: connectionState,
                    event: .authenticated(macName: result.macName)
                )
                startHeartbeatLoop()
            } else {
                activePairingChallenge?.errorMessage = result.message ?? "Pairing failed."
            }

        case .authResult(let result):
            macAccessibilityGranted = result.accessibilityGranted
            if result.authenticated {
                connectedMacID = result.macID
                preferredMacID = result.macID
                lastError = nil
                reconnectionPolicy.reset()
                activeTransport = isUSBConnection ? .usb : .wifi
                connectionState = ConnectionStateReducer.reduce(
                    state: connectionState,
                    event: .authenticated(macName: result.macName)
                )
                startHeartbeatLoop()
            } else if result.errorCode == .controllerBusy {
                // Another device is actively controlling the Mac; step aside calmly without bullying!
                userInitiatedDisconnect = true
                reconnectTask?.cancel()
                reconnectTask = nil
                teardownConnection(emitState: false)
                activeTransport = nil
                latencyMs = nil
                lastError = result.message
                connectionState = ConnectionStateReducer.reduce(
                    state: connectionState,
                    event: .macBusy(
                        macName: result.macName,
                        activeControllerName: result.activeControllerName ?? "another device"
                    )
                )
            } else if result.errorCode == .pairingRequired || result.errorCode == .unauthorized {
                // Re-pair cleanly if the Mac removed this iPhone from trusted devices.
                try? credentialStore.removePairedDevice(id: result.macID)
                pairedMacs = credentialStore.loadPairedDevices()
                startPairingHandshake(macName: result.macName)
            } else {
                lastError = result.message ?? "Authentication failed."
                disconnect()
            }

        case .heartbeat(let heartbeat):
            if heartbeat.isAck {
                let now = ProcessInfo.processInfo.systemUptime
                let rttMs = max(0, (now - heartbeat.sentAt) * 1000.0)
                if let existing = latencyMs {
                    latencyMs = existing * 0.65 + rttMs * 0.35
                } else {
                    latencyMs = rttMs
                }
            }

        case .serverStatus(let status):
            macAccessibilityGranted = status.accessibilityGranted

        case .disconnect(let payload):
            let name = currentTargetMac?.displayName ?? "Mac"
            if payload.suppressReconnect {
                userInitiatedDisconnect = true
                reconnectTask?.cancel()
                reconnectTask = nil
                teardownConnection(emitState: false)
                activeTransport = nil
                latencyMs = nil
                lastError = payload.reason
                if let reason = payload.reason, reason.hasPrefix("Control switched to ") {
                    let otherName = String(reason.dropFirst("Control switched to ".count))
                    connectionState = .busy(macName: name, activeControllerName: otherName)
                } else {
                    connectionState = .disconnected
                }
            } else {
                handleUnexpectedDisconnect(macName: name, reason: payload.reason)
            }

        case .error(let err):
            if err.code == .accessibilityMissing {
                macAccessibilityGranted = false
            }
            lastError = err.message

        default:
            break
        }
    }

    private func startPairingHandshake(macName: String) {
        let privKey = PairingCrypto.makeEphemeralKeyPair()
        ephemeralPrivateKey = privKey
        derivedPairingSecret = nil
        connectionState = ConnectionStateReducer.reduce(
            state: connectionState,
            event: .pairingRequired(macName: macName)
        )
        sendImmediate(.pairRequest(PairRequestPayload(
            clientID: clientID,
            clientName: clientName,
            clientPublicKey: privKey.publicKey.rawRepresentation.base64EncodedString()
        )))
    }

    private func startHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.connectionState.isConnected else { return }

                let elapsed = Date().timeIntervalSince(self.lastServerActivity)
                if elapsed > self.connectionTimeoutSeconds {
                    let name = self.currentTargetMac?.displayName ?? "Mac"
                    self.handleUnexpectedDisconnect(macName: name, reason: "Connection timed out")
                    return
                }

                let now = ProcessInfo.processInfo.systemUptime
                self.sendImmediate(.heartbeat(HeartbeatPayload(sentAt: now, isAck: false)))
                try? await Task.sleep(for: .seconds(PocketPointerProtocol.heartbeatIntervalSeconds))
            }
        }
    }

    private func handleUnexpectedDisconnect(macName: String, reason: String?) {
        let wasUSB = isUSBConnection
        teardownConnection(emitState: false)
        activeTransport = nil
        latencyMs = nil
        activePairingChallenge = nil

        guard !userInitiatedDisconnect else {
            connectionState = .disconnected
            return
        }

        connectionState = ConnectionStateReducer.reduce(
            state: connectionState,
            event: .connectionDropped(macName: macName, reason: reason)
        )
        if let reason {
            lastError = reason
        }

        if wasUSB {
            // Seamlessly fail over back to Wi-Fi discovery if USB cable was unplugged!
            onTransportDropped?()
        } else {
            scheduleAutoReconnectIfNeeded()
        }
    }

    private func scheduleAutoReconnectIfNeeded() {
        guard autoReconnectEnabled,
              !userInitiatedDisconnect,
              let mac = currentTargetMac,
              let endpoint = currentEndpoint,
              let delay = reconnectionPolicy.nextDelay() else {
            return
        }

        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self, !self.userInitiatedDisconnect else { return }
            self.connect(to: mac, endpoint: endpoint)
        }
    }

    private func teardownConnection(emitState: Bool) {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        mouseCoalescer.reset()

        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        isUSBConnection = false
        usbDecoder.reset()

        if emitState {
            activeTransport = nil
            connectionState = .disconnected
        }
    }

    private func sendImmediate(_ payload: MessagePayload) {
        guard let conn = connection else { return }
        let message = WireMessage(
            timestamp: ProcessInfo.processInfo.systemUptime,
            payload: payload
        )
        if isUSBConnection {
            guard let frame = try? LengthPrefixedFrameDecoder.encodeMessage(message) else { return }
            conn.send(content: frame, completion: .contentProcessed { _ in })
        } else {
            NetworkConfiguration.send(message, over: conn)
        }
    }
}
