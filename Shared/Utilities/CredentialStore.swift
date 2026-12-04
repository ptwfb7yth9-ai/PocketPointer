import Foundation
import Security

/// Abstraction for storing paired device credentials securely.
public protocol CredentialStoring: Sendable {
    func loadPairedDevices() -> [PairedDeviceRecord]
    func savePairedDevice(_ record: PairedDeviceRecord) throws
    func removePairedDevice(id: String) throws
    func removeAllPairedDevices() throws
    func loadOrCreateLocalDeviceID() -> String
}

public enum CredentialStoreError: Error, LocalizedError, Sendable {
    case encodingFailed
    case keychainFailure(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "Failed to serialize credential data."
        case .keychainFailure(let status):
            return "Keychain operation failed with status \(status)."
        }
    }
}

/// Apple Keychain-backed credential store using `Security.framework`.
/// Stores paired device shared secrets and local device identity securely on device.
public final class KeychainCredentialStore: CredentialStoring, @unchecked Sendable {
    private let service: String
    private let lock = NSLock()
    private static let pairedDevicesAccount = "paired_devices_v1"
    private static let localDeviceIDAccount = "local_device_id_v1"

    public init(service: String = "com.pocketpointer.credentials") {
        self.service = service
    }

    public func loadPairedDevices() -> [PairedDeviceRecord] {
        lock.lock()
        defer { lock.unlock() }

        guard let data = readItem(account: Self.pairedDevicesAccount) else {
            return []
        }
        return (try? JSONDecoder().decode([PairedDeviceRecord].self, from: data)) ?? []
    }

    public func savePairedDevice(_ record: PairedDeviceRecord) throws {
        lock.lock()
        defer { lock.unlock() }

        var devices = readDevicesUnlocked()
        if let index = devices.firstIndex(where: { $0.id == record.id }) {
            devices[index] = record
        } else {
            devices.append(record)
        }
        try writeDevicesUnlocked(devices)
    }

    public func removePairedDevice(id: String) throws {
        lock.lock()
        defer { lock.unlock() }

        var devices = readDevicesUnlocked()
        devices.removeAll { $0.id == id }
        try writeDevicesUnlocked(devices)
    }

    public func removeAllPairedDevices() throws {
        lock.lock()
        defer { lock.unlock() }

        deleteItem(account: Self.pairedDevicesAccount)
    }

    public func loadOrCreateLocalDeviceID() -> String {
        lock.lock()
        defer { lock.unlock() }

        if let data = readItem(account: Self.localDeviceIDAccount),
           let id = String(data: data, encoding: .utf8),
           !id.isEmpty {
            return id
        }

        let newID = UUID().uuidString
        if let data = newID.data(using: .utf8) {
            try? writeItem(data, account: Self.localDeviceIDAccount)
        }
        return newID
    }

    // MARK: - Private Keychain Operations

    private func readDevicesUnlocked() -> [PairedDeviceRecord] {
        guard let data = readItem(account: Self.pairedDevicesAccount) else {
            return []
        }
        return (try? JSONDecoder().decode([PairedDeviceRecord].self, from: data)) ?? []
    }

    private func writeDevicesUnlocked(_ devices: [PairedDeviceRecord]) throws {
        guard let data = try? JSONEncoder().encode(devices) else {
            throw CredentialStoreError.encodingFailed
        }
        try writeItem(data, account: Self.pairedDevicesAccount)
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private func readItem(account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    private func writeItem(_ data: Data, account: String) throws {
        let query = baseQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus != errSecSuccess {
                throw CredentialStoreError.keychainFailure(addStatus)
            }
            return
        }

        throw CredentialStoreError.keychainFailure(updateStatus)
    }

    private func deleteItem(account: String) {
        let query = baseQuery(account: account)
        SecItemDelete(query as CFDictionary)
    }
}

/// Thread-safe in-memory credential store for automated testing.
public final class InMemoryCredentialStore: CredentialStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var devices: [PairedDeviceRecord]
    private var deviceID: String

    public init(
        localDeviceID: String = UUID().uuidString,
        initialDevices: [PairedDeviceRecord] = []
    ) {
        self.deviceID = localDeviceID
        self.devices = initialDevices
    }

    public func loadPairedDevices() -> [PairedDeviceRecord] {
        lock.lock()
        defer { lock.unlock() }
        return devices
    }

    public func savePairedDevice(_ record: PairedDeviceRecord) throws {
        lock.lock()
        defer { lock.unlock() }
        if let index = devices.firstIndex(where: { $0.id == record.id }) {
            devices[index] = record
        } else {
            devices.append(record)
        }
    }

    public func removePairedDevice(id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        devices.removeAll { $0.id == id }
    }

    public func removeAllPairedDevices() throws {
        lock.lock()
        defer { lock.unlock() }
        devices.removeAll()
    }

    public func loadOrCreateLocalDeviceID() -> String {
        lock.lock()
        defer { lock.unlock() }
        return deviceID
    }
}
