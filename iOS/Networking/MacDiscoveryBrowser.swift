import Foundation
import Network
import Observation

/// Discovers PocketPointer Mac hosts on the local Wi-Fi network via Bonjour (`_pocketpointer._tcp`).
@MainActor
@Observable
public final class MacDiscoveryBrowser {
    public private(set) var discoveredMacs: [DiscoveredMac] = []
    public private(set) var isSearching: Bool = false
    public private(set) var browserError: String?

    private var browser: NWBrowser?
    private let queue = DispatchQueue(label: "com.pocketpointer.ios.browser", qos: .utility)
    private var endpointsByID: [String: NWEndpoint] = [:]

    public init() {}

    public func startSearching() {
        guard browser == nil else { return }

        let descriptor = NWBrowser.Descriptor.bonjourWithTXTRecord(
            type: PocketPointerProtocol.bonjourServiceType,
            domain: "local."
        )
        let params = NWParameters()
        params.includePeerToPeer = true

        let newBrowser = NWBrowser(for: descriptor, using: params)
        newBrowser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isSearching = true
                    self.browserError = nil
                case .failed(let error):
                    self.isSearching = false
                    self.browserError = error.localizedDescription
                    self.browser?.cancel()
                    self.browser = nil
                case .waiting(let error):
                    self.browserError = "Waiting for Local Network access: \(error.localizedDescription)"
                case .cancelled:
                    self.isSearching = false
                    self.browser = nil
                default:
                    break
                }
            }
        }

        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            let parsed = Self.parseResults(results)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.discoveredMacs = parsed.macs
                self.endpointsByID = parsed.endpoints
            }
        }

        browser = newBrowser
        isSearching = true
        newBrowser.start(queue: queue)
    }

    public func stopSearching() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    public func endpoint(for mac: DiscoveredMac) -> NWEndpoint? {
        endpointsByID[mac.id]
    }

    public func refresh() {
        stopSearching()
        discoveredMacs = []
        endpointsByID = [:]
        startSearching()
    }

    private nonisolated static func parseResults(
        _ results: Set<NWBrowser.Result>
    ) -> (macs: [DiscoveredMac], endpoints: [String: NWEndpoint]) {
        var macsByID: [String: DiscoveredMac] = [:]
        var endpoints: [String: NWEndpoint] = [:]

        for result in results {
            guard case .service(let name, _, _, _) = result.endpoint else { continue }
            var macID: String?
            var displayName = name
            var version: Int?
            var host: String?
            var port: UInt16?

            if case .bonjour(let txtRecord) = result.metadata {
                let parsed = NetworkConfiguration.parseBonjourTXTRecord(txtRecord)
                macID = parsed.macID
                if let txtName = parsed.macName, !txtName.isEmpty {
                    displayName = txtName
                }
                version = parsed.version
                host = parsed.host
                port = parsed.port
            }

            let identifier = macID ?? name
            let mac = DiscoveredMac(
                id: identifier,
                serviceName: name,
                displayName: displayName,
                macID: macID,
                protocolVersion: version,
                host: host,
                port: port
            )

            // If duplicate Bonjour entries exist for the same Mac, prefer one with a direct IPv4 host and valid port.
            if let existing = macsByID[identifier] {
                let existingHasIPv4 = existing.host.map { $0.allSatisfy { $0.isNumber || $0 == "." } } ?? false
                let newHasIPv4 = mac.host.map { $0.allSatisfy { $0.isNumber || $0 == "." } } ?? false
                let shouldReplace = (newHasIPv4 && !existingHasIPv4) || (mac.port != nil && existing.port == nil)
                if shouldReplace {
                    macsByID[identifier] = mac
                    endpoints[identifier] = result.endpoint
                }
            } else {
                macsByID[identifier] = mac
                endpoints[identifier] = result.endpoint
            }
        }

        let macs = macsByID.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
        return (macs, endpoints)
    }
}
