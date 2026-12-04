import Darwin
import Foundation
import Network

/// Local-network WebSocket server advertising `_pocketpointer._tcp` over Bonjour.
public final class PocketPointerServer: @unchecked Sendable {
    public struct Snapshot: Sendable, Equatable {
        public var isRunning: Bool = false
        public var port: UInt16? = nil
        public var localIPAddress: String? = nil
        public var connectedClientName: String? = nil
        public var connectedClientID: String? = nil
        public var pendingPairing: PendingPairingPrompt? = nil
        public var lastError: String? = nil
    }

    private final class ManagedConnection: @unchecked Sendable {
        let id = UUID()
        let connection: NWConnection
        let handler: ClientSessionHandler

        init(connection: NWConnection, handler: ClientSessionHandler) {
            self.connection = connection
            self.handler = handler
        }
    }

    private let queue = DispatchQueue(label: "com.pocketpointer.server.network", qos: .userInteractive)
    private let credentialStore: CredentialStoring
    private let inputRouter: InputCommandRouter
    private let controllerCoordinator: ActiveControllerCoordinator
    private let macID: String
    private let macName: String
    private let onStateChange: @Sendable (Snapshot) -> Void
    private let onPairedDevicesChanged: @Sendable () -> Void

    private var listener: NWListener?
    private var connections: [UUID: ManagedConnection] = [:]
    private var activeAuthenticatedConnectionID: UUID?
    private var watchdogTimer: DispatchSourceTimer?
    private var snapshot = Snapshot()

    public init(
        macName: String = Host.current().localizedName ?? "Mac",
        credentialStore: CredentialStoring,
        inputRouter: InputCommandRouter,
        controllerCoordinator: ActiveControllerCoordinator = ActiveControllerCoordinator(),
        onStateChange: @escaping @Sendable (Snapshot) -> Void,
        onPairedDevicesChanged: @escaping @Sendable () -> Void
    ) {
        self.macName = macName
        self.credentialStore = credentialStore
        self.macID = credentialStore.loadOrCreateLocalDeviceID()
        self.inputRouter = inputRouter
        self.controllerCoordinator = controllerCoordinator
        self.onStateChange = onStateChange
        self.onPairedDevicesChanged = onPairedDevicesChanged
    }

    public func start(port: UInt16 = PocketPointerProtocol.defaultPort) {
        queue.async { [weak self] in
            self?.startOnQueue(port: port)
        }
    }

    public func stop() {
        queue.async { [weak self] in
            self?.stopOnQueue()
        }
    }

    public func disconnectActiveClient() {
        queue.async { [weak self] in
            guard let self, let activeID = self.activeAuthenticatedConnectionID,
                  let managed = self.connections[activeID] else { return }
            NetworkConfiguration.send(
                WireMessage(payload: .disconnect(DisconnectPayload(reason: "Disconnected by Mac", suppressReconnect: true))),
                over: managed.connection
            )
            self.teardownConnection(id: activeID, reason: "Disconnected by Mac")
        }
    }

    public func denyPendingPairing() {
        queue.async { [weak self] in
            guard let self else { return }
            for managed in self.connections.values {
                managed.handler.denyPendingPairing()
            }
            self.snapshot.pendingPairing = nil
            self.emitSnapshot()
        }
    }

    public func revokePairedDevice(id: String) {
        queue.async { [weak self] in
            guard let self else { return }
            try? self.credentialStore.removePairedDevice(id: id)
            // Immediately drop any active connection from the revoked device.
            for (connID, managed) in self.connections where managed.handler.authenticatedClientID == id {
                NetworkConfiguration.send(
                    WireMessage(payload: .disconnect(DisconnectPayload(reason: "Device unpaired on Mac"))),
                    over: managed.connection
                )
                self.teardownConnection(id: connID, reason: "Device unpaired")
            }
            self.onPairedDevicesChanged()
        }
    }

    public func notifyAccessibilityStatusChanged(_ granted: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            for managed in self.connections.values {
                managed.handler.notifyAccessibilityStatusChanged(granted)
            }
        }
    }

    // MARK: - Internal Queue Operations

    private func startOnQueue(port: UInt16) {
        guard listener == nil else { return }

        do {
            let params = NetworkConfiguration.makeWebSocketParameters()
            let newListener: NWListener
            if port > 0, let nwPort = NWEndpoint.Port(rawValue: port) {
                newListener = try NWListener(using: params, on: nwPort)
            } else {
                newListener = try NWListener(using: params)
            }

            let localIP = Self.primaryLocalIPv4Address()
            let advertisedHost = localIP ?? ProcessInfo.processInfo.hostName
            let initialTxt = NetworkConfiguration.makeBonjourTXTRecord(
                macID: macID,
                macName: macName,
                host: advertisedHost,
                port: port > 0 ? port : nil
            )
            newListener.service = NWListener.Service(
                name: macName,
                type: PocketPointerProtocol.bonjourServiceType,
                txtRecord: initialTxt
            )

            newListener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    let boundPort = newListener.port?.rawValue
                    let readyIP = Self.primaryLocalIPv4Address()
                    let readyHost = readyIP ?? ProcessInfo.processInfo.hostName
                    if let boundPort {
                        let readyTxt = NetworkConfiguration.makeBonjourTXTRecord(
                            macID: self.macID,
                            macName: self.macName,
                            host: readyHost,
                            port: boundPort
                        )
                        newListener.service = NWListener.Service(
                            name: self.macName,
                            type: PocketPointerProtocol.bonjourServiceType,
                            txtRecord: readyTxt
                        )
                    }
                    self.snapshot.isRunning = true
                    self.snapshot.port = boundPort
                    self.snapshot.localIPAddress = readyIP
                    self.snapshot.lastError = nil
                    self.emitSnapshot()
                case .failed(let error):
                    self.snapshot.isRunning = false
                    self.snapshot.port = nil
                    self.snapshot.lastError = error.localizedDescription
                    self.stopOnQueue(preserveError: true)
                case .cancelled:
                    self.snapshot.isRunning = false
                    self.snapshot.port = nil
                    self.emitSnapshot()
                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }

            listener = newListener
            newListener.start(queue: queue)
            startWatchdog()
        } catch {
            snapshot.isRunning = false
            snapshot.lastError = "Failed to start server: \(error.localizedDescription)"
            emitSnapshot()
        }
    }

    private func stopOnQueue(preserveError: Bool = false) {
        watchdogTimer?.cancel()
        watchdogTimer = nil

        listener?.cancel()
        listener = nil

        let existingIDs = Array(connections.keys)
        for id in existingIDs {
            teardownConnection(id: id, reason: "Server stopped")
        }

        inputRouter.handleDisconnection()
        snapshot.isRunning = false
        snapshot.port = nil
        snapshot.connectedClientName = nil
        snapshot.connectedClientID = nil
        snapshot.pendingPairing = nil
        if !preserveError {
            snapshot.lastError = nil
        }
        emitSnapshot()
    }

    private func accept(_ connection: NWConnection) {
        var managedRef: ManagedConnection?
        let handler = ClientSessionHandler(
            macID: macID,
            macName: macName,
            transport: .wifi,
            credentialStore: credentialStore,
            inputRouter: inputRouter,
            controllerCoordinator: controllerCoordinator,
            send: { message in
                NetworkConfiguration.send(message, over: connection)
            },
            onEvent: { [weak self] event in
                self?.queue.async { [weak self] in
                    guard let self, let id = managedRef?.id else { return }
                    self.handleSessionEvent(event, for: id)
                }
            },
            onDisplaced: { [weak self] reason, suppressReconnect in
                self?.queue.async { [weak self] in
                    guard let self, let id = managedRef?.id, let managed = self.connections[id] else { return }
                    NetworkConfiguration.send(
                        WireMessage(payload: .disconnect(DisconnectPayload(reason: reason, suppressReconnect: suppressReconnect))),
                        over: managed.connection
                    )
                    self.teardownConnection(id: id, reason: reason)
                }
            }
        )

        let managed = ManagedConnection(connection: connection, handler: handler)
        managedRef = managed
        connections[managed.id] = managed

        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .failed(let error):
                self.teardownConnection(id: managed.id, reason: error.localizedDescription)
            case .cancelled:
                self.teardownConnection(id: managed.id, reason: "Connection closed")
            default:
                break
            }
        }

        connection.start(queue: queue)
        receiveNextMessage(for: managed)
    }

    private func receiveNextMessage(for managed: ManagedConnection) {
        managed.connection.receiveMessage { [weak self] content, context, _, error in
            guard let self else { return }

            if let error {
                self.teardownConnection(id: managed.id, reason: error.localizedDescription)
                return
            }

            if let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                as? NWProtocolWebSocket.Metadata,
               metadata.opcode == .close {
                self.teardownConnection(id: managed.id, reason: "Peer closed connection")
                return
            }

            if let data = content, !data.isEmpty {
                managed.handler.handleRawData(data)
            }

            if self.connections[managed.id] != nil {
                self.receiveNextMessage(for: managed)
            }
        }
    }

    private func handleSessionEvent(_ event: ServerSessionEvent, for connectionID: UUID) {
        switch event {
        case .pairingRequested(let prompt):
            snapshot.pendingPairing = prompt
            emitSnapshot()

        case .pairingCleared(let clientID):
            if snapshot.pendingPairing?.id == clientID {
                snapshot.pendingPairing = nil
                emitSnapshot()
            }

        case .authenticated(let clientID, let clientName):
            // Ensure only one active controlling connection exists at a time.
            if let oldID = activeAuthenticatedConnectionID, oldID != connectionID {
                teardownConnection(id: oldID, reason: "Replaced by newer connection")
            }
            activeAuthenticatedConnectionID = connectionID
            snapshot.connectedClientID = clientID
            snapshot.connectedClientName = clientName
            snapshot.pendingPairing = nil
            emitSnapshot()

        case .pairedDevicesChanged:
            onPairedDevicesChanged()

        case .disconnected:
            if activeAuthenticatedConnectionID == connectionID {
                activeAuthenticatedConnectionID = nil
                snapshot.connectedClientID = nil
                snapshot.connectedClientName = nil
                emitSnapshot()
            }
        }
    }

    private func teardownConnection(id: UUID, reason: String?) {
        guard let managed = connections.removeValue(forKey: id) else { return }
        managed.connection.stateUpdateHandler = nil
        managed.handler.close(reason: reason)
        managed.connection.cancel()

        if activeAuthenticatedConnectionID == id {
            activeAuthenticatedConnectionID = nil
            snapshot.connectedClientID = nil
            snapshot.connectedClientName = nil
            emitSnapshot()
        }
    }

    private func startWatchdog() {
        watchdogTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let cutoff = Date().addingTimeInterval(-PocketPointerProtocol.defaultConnectionTimeoutSeconds)
            let staleIDs = self.connections.compactMap { id, managed -> UUID? in
                managed.handler.lastActivity < cutoff ? id : nil
            }
            for id in staleIDs {
                self.teardownConnection(id: id, reason: "Connection timed out")
            }
        }
        watchdogTimer = timer
        timer.resume()
    }

    private func emitSnapshot() {
        onStateChange(snapshot)
    }

    /// Returns the Mac's primary non-loopback LAN IPv4 address (preferring Wi-Fi `en0`).
    private static func primaryLocalIPv4Address() -> String? {
        var addressList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addressList) == 0, let first = addressList else { return nil }
        defer { freeifaddrs(addressList) }

        var preferredEn0: String?
        var fallbackLAN: String?

        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let current = cursor {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && isRunning && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(
                    addr,
                    socklen_t(addr.pointee.sa_len),
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                ) == 0 {
                    let ip = String(decoding: hostBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                    let ifName = String(cString: current.pointee.ifa_name)
                    if ifName == "en0" {
                        preferredEn0 = ip
                    } else if fallbackLAN == nil && !ip.hasPrefix("169.254.") {
                        fallbackLAN = ip
                    }
                }
            }
            cursor = current.pointee.ifa_next
        }

        return preferredEn0 ?? fallbackLAN
    }
}
