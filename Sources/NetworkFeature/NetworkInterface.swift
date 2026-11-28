import Foundation
import SystemConfiguration

struct NetworkInterface: Equatable {
    let name: String
    let index: Int32

    init?(_ name: String?) {
        guard let name, !name.isEmpty, name.utf8.count < IFNAMSIZ, !name.utf8.contains(0),
              let index = Int32(exactly: if_nametoindex(name)), index > 0 else { return nil }
        self.name = name
        self.index = index
    }

    func counters() throws -> InterfaceCounters {
        var data = ifmibdata()
        var size = MemoryLayout.size(ofValue: data)
        var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, index, IFDATA_GENERAL]
        guard sysctl(&mib, UInt32(mib.count), &data, &size, nil, 0) == 0 else {
            throw NetworkReadError.systemError(errno)
        }
        let matches = withUnsafeBytes(of: data.ifmd_name) { $0.prefix(while: { $0 != 0 }).elementsEqual(name.utf8) }
        guard size == MemoryLayout<ifmibdata>.size, matches, data.ifmd_flags & UInt32(IFF_UP) != 0 else {
            throw NetworkReadError.interfaceUnavailable
        }
        return InterfaceCounters(received: data.ifmd_data.ifi_ibytes, sent: data.ifmd_data.ifi_obytes,
                                 bitsPerSecond: data.ifmd_data.ifi_baudrate)
    }

    static let globalKeys = ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6", "Setup:/Network/Global/IPv4",
                             "State:/Network/Interface", "State:/Network/Global/Proxies"]
    static let patterns = ["State:/Network/Service/[^/]+/IPv4", "State:/Network/Interface/[^/]+/Link"]

    static func primary(in store: SCDynamicStore) -> String? {
        primary(dictionary: { key in
            SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any]
        }, physicalFallback: physicalIPv4)
    }

    static func primary(dictionary: (String) -> [String: Any]?, physicalFallback: () -> String?) -> String? {
        guard let primary = dictionary(globalKeys[0])?["PrimaryInterface"] as? String
                ?? dictionary(globalKeys[1])?["PrimaryInterface"] as? String else { return nil }
        guard isTunnel(primary) else { return primary }
        if let order = dictionary(globalKeys[2])?["ServiceOrder"] as? [String] {
            for service in order {
                guard let config = dictionary("State:/Network/Service/\(service)/IPv4"),
                      config["Router"] is String, let name = config["InterfaceName"] as? String,
                      !isTunnel(name) else { continue }
                return name
            }
        }
        return physicalFallback() ?? primary
    }

    private static func physicalIPv4() -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var next = list
        while let node = next?.pointee {
            next = node.ifa_next
            let flags = Int32(bitPattern: node.ifa_flags)
            guard node.ifa_addr?.pointee.sa_family == UInt8(AF_INET),
                  flags & (IFF_UP | IFF_RUNNING) == (IFF_UP | IFF_RUNNING),
                  flags & (IFF_LOOPBACK | IFF_POINTOPOINT) == 0 else { continue }
            let name = String(cString: node.ifa_name)
            if !isTunnel(name) { return name }
        }
        return nil
    }

    static func isTunnel(_ name: String) -> Bool {
        ["utun", "ipsec", "ppp", "tun", "tap", "gif", "stf", "wg"].contains(where: name.hasPrefix)
    }
}
