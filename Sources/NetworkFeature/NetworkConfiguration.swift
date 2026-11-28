import Foundation
import Network
import SystemConfiguration

/// A local configuration snapshot for settings and popup presentation. Never used by the counter reader.
public struct NetworkConfiguration: Sendable, Equatable {
    public struct Interface: Sendable, Equatable, Identifiable {
        /// BSD name used by NetworkReader.selectInterface(_:).
        public let id: String
        public let name: String
        public internal(set) var type: String?
        public internal(set) var hardwareAddress: String?
    }

    public enum Address: Sendable, Equatable, CustomStringConvertible {
        case v4(IPv4Address)
        case v6(IPv6Address)

        public var description: String {
            switch self {
            case let .v4(ip): ip.debugDescription
            case let .v6(ip): ip.debugDescription
            }
        }

        init?(_ text: String) {
            guard !text.utf8.contains(0) else { return nil }
            var v4 = in_addr()
            if inet_pton(AF_INET, text, &v4) == 1, let address = IPv4Address(text) {
                self = .v4(address)
                return
            }
            var v6 = in6_addr()
            let parts = text.split(separator: "%", omittingEmptySubsequences: false)
            guard parts.count == 1 || parts.count == 2, inet_pton(AF_INET6, String(parts[0]), &v6) == 1,
                  let address = IPv6Address(text), parts.count == 1 || address.interface != nil else { return nil }
            self = .v6(address)
        }
    }

    /// Effective automatic selection, including Stats' physical-interface preference under a VPN.
    public let primaryInterface: String?
    /// The requested manual identifier (even when unplugged), or the automatic selection.
    public let selectedInterface: String?
    public let interfaces: [Interface]
    public let localIPv4: [IPv4Address]
    public let localIPv6: [IPv6Address]
    public let dnsServers: [Address]

    /// Run on demand off the UI thread. Does not resolve hostnames or contact DNS servers.
    public static func read(selectedInterface manual: String? = nil) throws -> Self {
        guard let store = SCDynamicStoreCreate(nil, "Better Stats Network Details" as CFString, nil, nil),
              let systemInterfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else {
            throw NetworkReadError.configurationUnavailable
        }
        let primary = NetworkInterface.primary(in: store)
        let interfaces = systemInterfaces.compactMap { device -> Interface? in
            guard let id = SCNetworkInterfaceGetBSDName(device) as String? else { return nil }
            return Interface(id: id, name: SCNetworkInterfaceGetLocalizedDisplayName(device) as String? ?? id,
                             type: SCNetworkInterfaceGetInterfaceType(device) as String?,
                             hardwareAddress: SCNetworkInterfaceGetHardwareAddressString(device) as String?)
        }
        let selected = manual ?? primary
        // Only real interface names may be inserted into dynamic store keys.
        guard let name = NetworkInterface(selected)?.name else {
            return Self(primaryInterface: primary, selectedInterface: selected, interfaces: interfaces,
                        localIPv4: [], localIPv6: [], dnsServers: [])
        }
        let keys = ["State:/Network/Interface/\(name)/IPv4", "State:/Network/Interface/\(name)/IPv6"]
        let patterns = ["State:/Network/Service/[^/]+/(IPv4|IPv6|DNS)"]
        guard let entries = SCDynamicStoreCopyMultiple(store, keys as CFArray, patterns as CFArray) as? [String: Any]
        else { throw NetworkReadError.configurationUnavailable }
        return Self(primary: primary, selected: name, interfaces: interfaces, entries: entries)
    }

    private init(primaryInterface: String?, selectedInterface: String?, interfaces: [Interface],
                 localIPv4: [IPv4Address], localIPv6: [IPv6Address], dnsServers: [Address]) {
        self.primaryInterface = primaryInterface
        self.selectedInterface = selectedInterface
        self.interfaces = interfaces
        self.localIPv4 = localIPv4
        self.localIPv6 = localIPv6
        self.dnsServers = dnsServers
    }

    init(primary: String?, selected: String, interfaces: [Interface], entries: [String: Any]) {
        func dictionary(_ key: String) -> [String: Any] { entries[key] as? [String: Any] ?? [:] }
        func addresses(_ key: String, _ field: String) -> [Address] {
            (dictionary(key)[field] as? [String] ?? []).compactMap(Address.init)
        }
        let prefix = "State:/Network/Interface/\(selected)"
        let v4 = addresses("\(prefix)/IPv4", "Addresses").compactMap { if case .v4(let ip) = $0 { ip } else { nil } }
        let v6 = addresses("\(prefix)/IPv6", "Addresses").compactMap { if case .v6(let ip) = $0 { ip } else { nil } }
        var dns: [Address] = []
        for key in entries.keys.sorted() where key.hasPrefix("State:/Network/Service/") && key.hasSuffix("/DNS") {
            let service = key.dropLast(3)
            guard ["IPv4", "IPv6"].contains(where: { dictionary(service + $0)["InterfaceName"] as? String == selected })
            else { continue }
            for server in addresses(key, "ServerAddresses") where !dns.contains(server) { dns.append(server) }
        }
        self.init(primaryInterface: primary, selectedInterface: selected, interfaces: interfaces,
                  localIPv4: v4, localIPv6: v6, dnsServers: dns)
    }
}
