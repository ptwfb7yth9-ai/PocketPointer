import Foundation
import Network

/// Loopback-only (`127.0.0.1`) TCP listener on iOS that accepts direct USB tunnels from
/// macOS `usbmuxd`. Never reachable over Wi-Fi — only over a physical USB cable.
public final class USBLocalServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.pocketpointer.ios.usblistener", qos: .userInteractive)
    private let port: UInt16
    private let onIncomingConnection: @Sendable (NWConnection) -> Void

    private var listener: NWListener?
    private var isReady: Bool = false
    private var shouldBeRunning: Bool = false
    private var generation: UInt64 = 0

    public init(
        port: UInt16 = PocketPointerProtocol.usbLoopbackPort,
        onIncomingConnection: @escaping @Sendable (NWConnection) -> Void
    ) {
        self.port = port
        self.onIncomingConnection = onIncomingConnection
    }

    public func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.shouldBeRunning = true
            if self.listener == nil {
                self.startOnQueue()
            }
        }
    }

    /// Cleanly tears down a potentially suspended listener (e.g. after iOS lock/sleep),
    /// waits for it to finish unbinding port `47891`, and binds a fresh loopback listener.
    public func restart() {
        queue.async { [weak self] in
            guard let self else { return }
            self.shouldBeRunning = true
            self.generation &+= 1
            let currentGen = self.generation

            if let existing = self.listener {
                self.listener = nil
                self.isReady = false
                existing.newConnectionHandler = nil
                existing.stateUpdateHandler = { [weak self] state in
                    if case .cancelled = state {
                        self?.queue.asyncAfter(deadline: .now() + .milliseconds(80)) { [weak self] in
                            guard let self, self.shouldBeRunning, self.generation == currentGen, self.listener == nil else {
                                return
                            }
                            self.startOnQueue()
                        }
                    }
                }
                existing.cancel()
            } else {
                self.startOnQueue()
            }
        }
    }

    public func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.shouldBeRunning = false
            self.generation &+= 1
            self.isReady = false
            self.listener?.stateUpdateHandler = nil
            self.listener?.newConnectionHandler = nil
            self.listener?.cancel()
            self.listener = nil
        }
    }

    private func startOnQueue() {
        guard shouldBeRunning, listener == nil, let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        let currentGen = generation

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 5
        tcpOptions.keepaliveInterval = 3
        tcpOptions.keepaliveCount = 3

        let params = NWParameters(tls: nil, tcp: tcpOptions)
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)

        do {
            let newListener = try NWListener(using: params)
            newListener.stateUpdateHandler = { [weak self] state in
                guard let self, self.generation == currentGen else { return }
                switch state {
                case .ready:
                    self.isReady = true

                case .failed:
                    self.isReady = false
                    newListener.stateUpdateHandler = nil
                    newListener.newConnectionHandler = nil
                    newListener.cancel()
                    if self.listener === newListener {
                        self.listener = nil
                    }
                    // Retry automatically after transient bind failures (e.g. EADDRINUSE right after resume).
                    if self.shouldBeRunning {
                        self.queue.asyncAfter(deadline: .now() + .milliseconds(450)) { [weak self] in
                            guard let self, self.shouldBeRunning, self.generation == currentGen, self.listener == nil else {
                                return
                            }
                            self.startOnQueue()
                        }
                    }

                case .cancelled:
                    self.isReady = false
                    if self.listener === newListener {
                        self.listener = nil
                    }

                default:
                    break
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                self?.onIncomingConnection(connection)
            }

            listener = newListener
            newListener.start(queue: queue)
        } catch {
            listener = nil
            if shouldBeRunning {
                queue.asyncAfter(deadline: .now() + .milliseconds(450)) { [weak self] in
                    guard let self, self.shouldBeRunning, self.generation == currentGen, self.listener == nil else {
                        return
                    }
                    self.startOnQueue()
                }
            }
        }
    }
}
