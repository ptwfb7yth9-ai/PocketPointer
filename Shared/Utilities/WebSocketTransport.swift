import Foundation
import Network

/// Shared Network.framework helpers for low-latency WebSocket connections and Bonjour TXT records.
public enum NetworkConfiguration {
    /// Creates NWParameters configured for low-latency WebSocket over TCP (`TCP_NODELAY`).
    public static func makeWebSocketParameters() -> NWParameters {
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 10
        tcpOptions.keepaliveInterval = 5
        tcpOptions.keepaliveCount = 3

        let params = NWParameters(tls: nil, tcp: tcpOptions)
        params.includePeerToPeer = true

        let wsOptions = NWProtocolWebSocket.Options()
        wsOptions.autoReplyPing = true
        wsOptions.maximumMessageSize = PocketPointerProtocol.maxFrameSizeBytes
        params.defaultProtocolStack.applicationProtocols.insert(wsOptions, at: 0)

        return params
    }

    public static func makeBonjourTXTRecord(
        macID: String,
        macName: String,
        host: String? = nil,
        port: UInt16? = nil
    ) -> NWTXTRecord {
        var record = NWTXTRecord()
        record["id"] = macID
        record["name"] = macName
        record["v"] = String(PocketPointerProtocol.currentVersion)
        if let host, !host.isEmpty {
            record["host"] = host
        }
        if let port, port > 0 {
            record["port"] = String(port)
        }
        return record
    }

    public static func parseBonjourTXTRecord(
        _ record: NWTXTRecord
    ) -> (macID: String?, macName: String?, version: Int?, host: String?, port: UInt16?) {
        let macID = record["id"]
        let macName = record["name"]
        let version = record["v"].flatMap(Int.init)
        let host = record["host"]
        let port = record["port"].flatMap(UInt16.init)
        return (macID, macName, version, host, port)
    }

    /// Constructs a valid `ws://` URL suitable for `NWEndpoint.url(...)` (handling IPv6 brackets and zone IDs).
    public static func makeWebSocketURL(host: String, port: UInt16) -> URL? {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, port > 0 else { return nil }
        // Strip IPv6 interface scope (e.g. %en0) if present for RFC 3986 URL compatibility.
        let cleanHost = trimmed.split(separator: "%", maxSplits: 1).first.map(String.init) ?? trimmed
        let formattedHost = cleanHost.contains(":") && !cleanHost.hasPrefix("[")
            ? "[\(cleanHost)]"
            : cleanHost
        return URL(string: "ws://\(formattedHost):\(port)/")
    }

    /// Sends an encoded `WireMessage` as a single WebSocket binary/text frame.
    public static func send(
        _ message: WireMessage,
        over connection: NWConnection,
        completion: (@Sendable (Error?) -> Void)? = nil
    ) {
        let data: Data
        do {
            data = try MessageCodec.encode(message)
        } catch {
            completion?(error)
            return
        }

        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(
            identifier: "PocketPointerMessage",
            metadata: [metadata]
        )

        connection.send(
            content: data,
            contentContext: context,
            isComplete: true,
            completion: .contentProcessed { error in
                completion?(error)
            }
        )
    }
}
