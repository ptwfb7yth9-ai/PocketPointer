import Darwin
import Foundation

/// Connects over macOS `usbmuxd` (`/var/run/usbmuxd`) to PocketPointer running on a USB-attached iPhone.
/// Provides a direct, Wi-Fi-independent, low-latency fallback transport sharing the exact same
/// Curve25519 pairing, Keychain trust store, HMAC auth, and `ClientSessionHandler`.
public final class USBMuxBridge: @unchecked Sendable {
    public struct Snapshot: Sendable, Equatable {
        public var attachedUSBDeviceCount: Int = 0
        public var connectedClientName: String? = nil
        public var connectedClientID: String? = nil
        public var pendingPairing: PendingPairingPrompt? = nil
    }

    private final class ActiveTunnel: @unchecked Sendable {
        let deviceID: Int
        let fd: Int32
        let handler: ClientSessionHandler
        let readSource: DispatchSourceRead
        var decoder = LengthPrefixedFrameDecoder()
        var isClosed = false

        init(deviceID: Int, fd: Int32, handler: ClientSessionHandler, readSource: DispatchSourceRead) {
            self.deviceID = deviceID
            self.fd = fd
            self.handler = handler
            self.readSource = readSource
        }
    }

    private let controlQueue = DispatchQueue(label: "com.pocketpointer.usbmux.control", qos: .utility)
    private let ioQueue = DispatchQueue(label: "com.pocketpointer.usbmux.io", qos: .userInteractive)
    private let macID: String
    private let macName: String
    private let credentialStore: CredentialStoring
    private let inputRouter: InputCommandRouter
    private let controllerCoordinator: ActiveControllerCoordinator
    private let onStateChange: @Sendable (Snapshot) -> Void
    private let onPairedDevicesChanged: @Sendable () -> Void

    private var isRunning = false
    private var listenFD: Int32 = -1
    private var attachedDeviceIDs: Set<Int> = []
    private var activeTunnel: ActiveTunnel?
    private var retryTimer: DispatchSourceTimer?
    private var snapshot = Snapshot()

    private static let socketPath = "/var/run/usbmuxd"
    private static let protocolVersionPlist: UInt32 = 1
    private static let messageTypePlist: UInt32 = 8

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

    public func start() {
        controlQueue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.isRunning = true
            self.startRetryTimer()
            self.startListenLoop()
        }
    }

    public func stop() {
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.isRunning = false
            self.retryTimer?.cancel()
            self.retryTimer = nil
            if self.listenFD >= 0 {
                Darwin.shutdown(self.listenFD, SHUT_RDWR)
                Darwin.close(self.listenFD)
                self.listenFD = -1
            }
            self.attachedDeviceIDs.removeAll()
            self.ioQueue.async { [weak self] in
                self?.teardownActiveTunnel(reason: "Server stopped")
            }
            self.snapshot = Snapshot()
            self.emitSnapshot()
        }
    }

    public func disconnectActiveClient() {
        ioQueue.async { [weak self] in
            guard let self, let tunnel = self.activeTunnel else { return }
            self.sendMessage(
                WireMessage(payload: .disconnect(DisconnectPayload(reason: "Disconnected by Mac", suppressReconnect: true))),
                to: tunnel.fd
            )
            self.teardownActiveTunnel(reason: "Disconnected by Mac")
        }
    }

    public func denyPendingPairing() {
        ioQueue.async { [weak self] in
            guard let self, let tunnel = self.activeTunnel else { return }
            tunnel.handler.denyPendingPairing()
            self.snapshot.pendingPairing = nil
            self.emitSnapshot()
        }
    }

    public func revokePairedDevice(id: String) {
        ioQueue.async { [weak self] in
            guard let self, let tunnel = self.activeTunnel,
                  tunnel.handler.authenticatedClientID == id else { return }
            self.sendMessage(
                WireMessage(payload: .disconnect(DisconnectPayload(reason: "Device unpaired on Mac"))),
                to: tunnel.fd
            )
            self.teardownActiveTunnel(reason: "Device unpaired")
        }
    }

    public func notifyAccessibilityStatusChanged(_ granted: Bool) {
        ioQueue.async { [weak self] in
            self?.activeTunnel?.handler.notifyAccessibilityStatusChanged(granted)
        }
    }

    // MARK: - usbmuxd Listen Loop

    private func startListenLoop() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            while self.isRunningCheck() {
                guard let fd = Self.openUSBMuxSocket() else {
                    Thread.sleep(forTimeInterval: 3.0)
                    continue
                }

                self.controlQueue.sync { self.listenFD = fd }

                let listenReq: [String: Any] = [
                    "MessageType": "Listen",
                    "ClientVersionString": "1.0",
                    "ProgName": "PocketPointerMac"
                ]

                guard Self.sendMuxPlist(listenReq, tag: 1, fd: fd),
                      let ack = Self.readMuxPlist(fd: fd),
                      (ack["MessageType"] as? String) == "Result",
                      (ack["Number"] as? Int) == 0 else {
                    Darwin.close(fd)
                    self.controlQueue.sync { if self.listenFD == fd { self.listenFD = -1 } }
                    Thread.sleep(forTimeInterval: 3.0)
                    continue
                }

                while self.isRunningCheck(), let event = Self.readMuxPlist(fd: fd) {
                    self.handleMuxEvent(event)
                }

                Darwin.close(fd)
                self.controlQueue.sync {
                    if self.listenFD == fd { self.listenFD = -1 }
                    self.attachedDeviceIDs.removeAll()
                    self.snapshot.attachedUSBDeviceCount = 0
                    self.emitSnapshot()
                }
                if self.isRunningCheck() {
                    Thread.sleep(forTimeInterval: 2.0)
                }
            }
        }
    }

    private func isRunningCheck() -> Bool {
        controlQueue.sync { isRunning }
    }

    private func handleMuxEvent(_ dict: [String: Any]) {
        guard let type = dict["MessageType"] as? String else { return }

        if type == "Attached",
           let deviceID = dict["DeviceID"] as? Int,
           let props = dict["Properties"] as? [String: Any],
           (props["ConnectionType"] as? String) == "USB" {
            controlQueue.async { [weak self] in
                guard let self else { return }
                self.attachedDeviceIDs.insert(deviceID)
                self.snapshot.attachedUSBDeviceCount = self.attachedDeviceIDs.count
                self.emitSnapshot()
                self.attemptConnectIfNeeded()
            }
        } else if type == "Detached", let deviceID = dict["DeviceID"] as? Int {
            controlQueue.async { [weak self] in
                guard let self else { return }
                self.attachedDeviceIDs.remove(deviceID)
                self.snapshot.attachedUSBDeviceCount = self.attachedDeviceIDs.count
                self.emitSnapshot()
                self.ioQueue.async { [weak self] in
                    if self?.activeTunnel?.deviceID == deviceID {
                        self?.teardownActiveTunnel(reason: "USB cable disconnected")
                    }
                }
            }
        }
    }

    private func startRetryTimer() {
        retryTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: controlQueue)
        timer.schedule(deadline: .now() + 1.0, repeating: 1.2)
        timer.setEventHandler { [weak self] in
            self?.checkStaleTunnelAndAttemptConnect()
        }
        retryTimer = timer
        timer.resume()
    }

    private func checkStaleTunnelAndAttemptConnect() {
        guard isRunning else { return }
        let devices = Array(attachedDeviceIDs)

        ioQueue.async { [weak self] in
            guard let self else { return }

            // Drop half-open USB tunnels (e.g. if iPhone/iPad went to sleep unexpectedly)
            // so we can immediately reconnect on wake.
            if let tunnel = self.activeTunnel {
                let idle = Date().timeIntervalSince(tunnel.handler.lastActivity)
                if idle > PocketPointerProtocol.defaultConnectionTimeoutSeconds {
                    self.teardownActiveTunnel(reason: "USB connection timed out")
                } else {
                    return
                }
            }

            guard !devices.isEmpty else { return }
            for deviceID in devices {
                if let tunnelFD = self.connectToDevice(deviceID: deviceID, port: PocketPointerProtocol.usbLoopbackPort) {
                    self.installActiveTunnel(deviceID: deviceID, fd: tunnelFD)
                    break
                }
            }
        }
    }

    private func attemptConnectIfNeeded() {
        checkStaleTunnelAndAttemptConnect()
    }

    private func connectToDevice(deviceID: Int, port: UInt16) -> Int32? {
        guard let fd = Self.openUSBMuxSocket() else { return nil }

        let req: [String: Any] = [
            "MessageType": "Connect",
            "ClientVersionString": "1.0",
            "ProgName": "PocketPointerMac",
            "DeviceID": deviceID,
            "PortNumber": Int(port.byteSwapped)
        ]

        guard Self.sendMuxPlist(req, tag: 2, fd: fd),
              let reply = Self.readMuxPlist(fd: fd),
              (reply["MessageType"] as? String) == "Result",
              (reply["Number"] as? Int) == 0 else {
            Darwin.close(fd)
            return nil
        }

        // Switch tunnel FD to non-blocking for event-driven DispatchSourceRead.
        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }
        return fd
    }

    private func installActiveTunnel(deviceID: Int, fd: Int32) {
        var tunnelRef: ActiveTunnel?

        let handler = ClientSessionHandler(
            macID: macID,
            macName: macName,
            transport: .usb,
            credentialStore: credentialStore,
            inputRouter: inputRouter,
            controllerCoordinator: controllerCoordinator,
            send: { [weak self] message in
                self?.ioQueue.async { [weak self] in
                    guard let self, let tunnel = tunnelRef, !tunnel.isClosed else { return }
                    self.sendMessage(message, to: tunnel.fd)
                }
            },
            onEvent: { [weak self] event in
                self?.ioQueue.async { [weak self] in
                    self?.handleSessionEvent(event, deviceID: deviceID)
                }
            },
            onDisplaced: { [weak self] reason, suppressReconnect in
                self?.ioQueue.async { [weak self] in
                    guard let self, let tunnel = tunnelRef, !tunnel.isClosed else { return }
                    self.sendMessage(
                        WireMessage(payload: .disconnect(DisconnectPayload(reason: reason, suppressReconnect: suppressReconnect))),
                        to: tunnel.fd
                    )
                    self.teardownActiveTunnel(reason: reason)
                }
            }
        )

        let readSource = DispatchSource.makeReadSource(fileDescriptor: fd, queue: ioQueue)
        let tunnel = ActiveTunnel(deviceID: deviceID, fd: fd, handler: handler, readSource: readSource)
        tunnelRef = tunnel
        activeTunnel = tunnel

        readSource.setEventHandler { [weak self] in
            guard let self, !tunnel.isClosed else { return }
            var buffer = [UInt8](repeating: 0, count: 16_384)
            while true {
                let n = Darwin.read(fd, &buffer, buffer.count)
                if n > 0 {
                    do {
                        let frames = try tunnel.decoder.append(Data(buffer[0..<n]))
                        for frame in frames {
                            tunnel.handler.handleRawData(frame)
                        }
                    } catch {
                        self.teardownActiveTunnel(reason: "USB framing error")
                        return
                    }
                } else if n == 0 {
                    self.teardownActiveTunnel(reason: "USB peer closed connection")
                    return
                } else {
                    if errno == EAGAIN || errno == EWOULDBLOCK {
                        break
                    }
                    self.teardownActiveTunnel(reason: "USB connection dropped")
                    return
                }
            }
        }

        readSource.setCancelHandler {
            Darwin.close(fd)
        }

        readSource.resume()
    }

    private func handleSessionEvent(_ event: ServerSessionEvent, deviceID: Int) {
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
            snapshot.connectedClientID = clientID
            snapshot.connectedClientName = clientName
            snapshot.pendingPairing = nil
            emitSnapshot()

        case .pairedDevicesChanged:
            onPairedDevicesChanged()

        case .disconnected:
            if activeTunnel?.deviceID == deviceID {
                snapshot.connectedClientID = nil
                snapshot.connectedClientName = nil
                snapshot.pendingPairing = nil
                emitSnapshot()
            }
        }
    }

    private func teardownActiveTunnel(reason: String?) {
        guard let tunnel = activeTunnel else { return }
        activeTunnel = nil
        if !tunnel.isClosed {
            tunnel.isClosed = true
            tunnel.handler.close(reason: reason)
            tunnel.readSource.cancel()
        }
        snapshot.connectedClientID = nil
        snapshot.connectedClientName = nil
        snapshot.pendingPairing = nil
        emitSnapshot()
    }

    private func sendMessage(_ message: WireMessage, to fd: Int32) {
        guard let frame = try? LengthPrefixedFrameDecoder.encodeMessage(message) else { return }
        if !Self.writeAll(frame, to: fd) {
            teardownActiveTunnel(reason: "USB write failed")
        }
    }

    private func emitSnapshot() {
        onStateChange(snapshot)
    }

    // MARK: - Low-Level POSIX Socket & usbmuxd Plist Helpers

    private static func openUSBMuxSocket() -> Int32? {
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }

        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8CString)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard pathBytes.count <= maxLen else {
            Darwin.close(fd)
            return nil
        }

        withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dest in
                for i in 0..<pathBytes.count {
                    dest[i] = pathBytes[i]
                }
            }
        }

        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                Darwin.connect(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }

        guard result == 0 else {
            Darwin.close(fd)
            return nil
        }
        return fd
    }

    private static func sendMuxPlist(_ dict: [String: Any], tag: UInt32, fd: Int32) -> Bool {
        guard let body = try? PropertyListSerialization.data(
            fromPropertyList: dict,
            format: .xml,
            options: 0
        ) else { return false }

        let totalLength = UInt32(16 + body.count)
        var packet = Data(capacity: Int(totalLength))
        var leLen = totalLength.littleEndian
        var leVer = protocolVersionPlist.littleEndian
        var leMsg = messageTypePlist.littleEndian
        var leTag = tag.littleEndian

        withUnsafeBytes(of: &leLen) { packet.append(contentsOf: $0) }
        withUnsafeBytes(of: &leVer) { packet.append(contentsOf: $0) }
        withUnsafeBytes(of: &leMsg) { packet.append(contentsOf: $0) }
        withUnsafeBytes(of: &leTag) { packet.append(contentsOf: $0) }
        packet.append(body)

        return writeAll(packet, to: fd)
    }

    private static func readMuxPlist(fd: Int32) -> [String: Any]? {
        guard let header = readExact(count: 16, from: fd) else { return nil }
        let totalLength: UInt32 = header.withUnsafeBytes { raw in
            UInt32(littleEndian: raw.load(as: UInt32.self))
        }
        guard totalLength >= 16, totalLength <= 1_048_576 else { return nil }
        let bodyCount = Int(totalLength) - 16
        guard let body = readExact(count: bodyCount, from: fd),
              let plist = try? PropertyListSerialization.propertyList(from: body, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist
    }

    private static func readExact(count: Int, from fd: Int32) -> Data? {
        guard count > 0 else { return Data() }
        var data = Data(count: count)
        var bytesRead = 0
        while bytesRead < count {
            let n = data.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.read(fd, base.advanced(by: bytesRead), count - bytesRead)
            }
            if n > 0 {
                bytesRead += n
            } else if n < 0 && errno == EINTR {
                continue
            } else {
                return nil
            }
        }
        return data
    }

    private static func writeAll(_ data: Data, to fd: Int32) -> Bool {
        var totalWritten = 0
        let count = data.count
        var retries = 0
        while totalWritten < count {
            let n = data.withUnsafeBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return Darwin.write(fd, base.advanced(by: totalWritten), count - totalWritten)
            }
            if n > 0 {
                totalWritten += n
                retries = 0
            } else if n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) {
                retries += 1
                if retries > 100 { return false }
                usleep(1000)
            } else {
                return false
            }
        }
        return true
    }
}
