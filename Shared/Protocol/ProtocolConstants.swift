import Foundation

/// Protocol version and wire-level constants shared between PocketPointer iOS and macOS.
public enum PocketPointerProtocol {
    public static let currentVersion: Int = 1
    public static let bonjourServiceType: String = "_pocketpointer._tcp"
    public static let defaultPort: UInt16 = 0 // 0 = ephemeral OS-assigned port advertised via Bonjour
    public static let usbLoopbackPort: UInt16 = 47891
    public static let maxFrameSizeBytes: Int = 64 * 1024
    public static let maxTextInputLength: Int = 4096
    public static let maxMouseDelta: Double = 10_000.0
    public static let maxScrollDelta: Double = 10_000.0
    public static let maxKeyCode: UInt16 = 0x7F
    public static let heartbeatIntervalSeconds: TimeInterval = 5.0
    public static let defaultConnectionTimeoutSeconds: TimeInterval = 15.0
    public static let pairingCodeLength: Int = 6
    public static let pairingExpirationSeconds: TimeInterval = 120.0
    public static let maxPairingAttempts: Int = 5
}
