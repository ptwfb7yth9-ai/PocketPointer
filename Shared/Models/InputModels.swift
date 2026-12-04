import Foundation

public enum MouseButton: String, Codable, Sendable, CaseIterable {
    case left
    case right
    case middle
}

public enum ButtonAction: String, Codable, Sendable {
    case down
    case up
    case click
    case doubleClick
}

public enum ScrollPhase: String, Codable, Sendable {
    case began
    case changed
    case ended
    case cancelled
}

public enum KeyAction: String, Codable, Sendable {
    case down
    case up
}

public enum MediaCommand: String, Codable, Sendable, CaseIterable {
    case volumeUp
    case volumeDown
    case mute
    case playPause
    case nextTrack
    case previousTrack
    case brightnessUp
    case brightnessDown
}

public enum SystemAction: String, Codable, Sendable, CaseIterable, Identifiable {
    case missionControl
    case appExpose
    case showDesktop
    case spotlight
    case appSwitcherNext
    case appSwitcherPrevious
    case spaceLeft
    case spaceRight
    case navigateBack
    case navigateForward
    case zoomIn
    case zoomOut
    case smartZoom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show Desktop"
        case .spotlight: return "Spotlight"
        case .appSwitcherNext: return "Next App (⌘Tab)"
        case .appSwitcherPrevious: return "Previous App (⌘⇧Tab)"
        case .spaceLeft: return "Previous Space"
        case .spaceRight: return "Next Space"
        case .navigateBack: return "Navigate Back (⌘[)"
        case .navigateForward: return "Navigate Forward (⌘])"
        case .zoomIn: return "Zoom In (⌘+)"
        case .zoomOut: return "Zoom Out (⌘-)"
        case .smartZoom: return "Reset Zoom (⌘0)"
        }
    }

    public var symbolName: String {
        switch self {
        case .missionControl: return "rectangle.3.group"
        case .appExpose: return "squares.leading.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .spotlight: return "magnifyingglass"
        case .appSwitcherNext: return "square.stack.3d.forward.dottedline"
        case .appSwitcherPrevious: return "square.stack.3d.forward.dottedline.fill"
        case .spaceLeft: return "arrow.left.square"
        case .spaceRight: return "arrow.right.square"
        case .navigateBack: return "chevron.left"
        case .navigateForward: return "chevron.right"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .smartZoom: return "1.magnifyingglass"
        }
    }
}

public enum ProtocolErrorCode: String, Codable, Sendable {
    case unsupportedVersion
    case invalidMessage
    case unauthorized
    case pairingRequired
    case pairingFailed
    case pairingExpired
    case pairingDenied
    case rateLimited
    case accessibilityMissing
    case controllerBusy
    case internalError
}

public enum ConnectionTransport: String, Codable, Equatable, Sendable {
    case wifi
    case usb

    public var label: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .usb: return "USB"
        }
    }

    public var symbolName: String {
        switch self {
        case .wifi: return "wifi"
        case .usb: return "cable.connector"
        }
    }
}

/// High-level client connection states synchronized with the UI.
public enum ConnectionState: Equatable, Sendable {
    case disconnected
    case searching
    case connecting(macName: String)
    case awaitingPairing(macName: String)
    case connected(macName: String)
    case busy(macName: String, activeControllerName: String)
    case connectionLost(macName: String, reason: String?)

    public var label: String {
        switch self {
        case .disconnected: return "Disconnected"
        case .searching: return "Searching"
        case .connecting: return "Connecting"
        case .awaitingPairing: return "Pairing Required"
        case .connected: return "Connected"
        case .busy: return "In Use"
        case .connectionLost: return "Connection Lost"
        }
    }

    public var macName: String? {
        switch self {
        case .disconnected, .searching:
            return nil
        case .connecting(let name),
             .awaitingPairing(let name),
             .connected(let name),
             .busy(let name, _),
             .connectionLost(let name, _):
            return name
        }
    }

    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// Represents a Mac advertised via Bonjour on the local Wi-Fi network.
public struct DiscoveredMac: Identifiable, Hashable, Sendable {
    public let id: String          // Bonjour service name or macID from TXT
    public let serviceName: String
    public let displayName: String
    public let macID: String?
    public let protocolVersion: Int?
    public let host: String?
    public let port: UInt16?

    public init(
        id: String,
        serviceName: String,
        displayName: String,
        macID: String? = nil,
        protocolVersion: Int? = nil,
        host: String? = nil,
        port: UInt16? = nil
    ) {
        self.id = id
        self.serviceName = serviceName
        self.displayName = displayName
        self.macID = macID
        self.protocolVersion = protocolVersion
        self.host = host
        self.port = port
    }

    public var webSocketURL: URL? {
        guard let host, !host.isEmpty, let port, port > 0 else { return nil }
        return NetworkConfiguration.makeWebSocketURL(host: host, port: port)
    }
}

/// Persisted trust relationship between an iPhone and a Mac.
public struct PairedDeviceRecord: Codable, Identifiable, Hashable, Sendable {
    public let id: String          // remote device ID (macID on iOS, clientID on macOS)
    public var name: String
    public let sharedSecret: Data  // 32-byte symmetric key derived via Curve25519 ECDH
    public let pairedAt: Date
    public var lastConnectedAt: Date

    public init(
        id: String,
        name: String,
        sharedSecret: Data,
        pairedAt: Date = Date(),
        lastConnectedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.sharedSecret = sharedSecret
        self.pairedAt = pairedAt
        self.lastConnectedAt = lastConnectedAt
    }
}
