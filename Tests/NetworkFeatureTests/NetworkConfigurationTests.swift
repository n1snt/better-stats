import XCTest
@testable import NetworkFeature

final class NetworkConfigurationTests: XCTestCase {
    // Synthetic RFC documentation addresses; service/interface association follows
    // Modules/Net/readers.swift:515–526 (d57b39db), not the machine's global DNS.
    func testManualInterfaceKeepsItsOwnAddressesAndDNS() {
        let fixture: [String: Any] = [
            "State:/Network/Interface/en3/IPv4": ["Addresses": ["192.0.2.1", "127.1", "::1", "192.0.2.1\u{0}x"]],
            "State:/Network/Interface/en3/IPv6": ["Addresses": ["2001:db8::7", "bogus"]],
            "State:/Network/Service/lan/IPv6": ["InterfaceName": "en3"],
            "State:/Network/Service/lan/DNS": ["ServerAddresses": ["2001:db8::53", "192.0.2.53", "192.0.2.53"]],
            "State:/Network/Service/wifi/IPv4": ["InterfaceName": "en0"],
            "State:/Network/Service/wifi/DNS": ["ServerAddresses": ["198.51.100.53"]]
        ]
        let config = NetworkConfiguration(primary: "en0", selected: "en3", interfaces: [], entries: fixture)
        XCTAssertEqual(config.primaryInterface, "en0")
        XCTAssertEqual(config.selectedInterface, "en3")
        XCTAssertEqual(config.localIPv4.map(\.debugDescription), ["192.0.2.1"])
        XCTAssertEqual(config.localIPv6.map(\.debugDescription), ["2001:db8::7"])
        XCTAssertEqual(config.dnsServers.map(\.description), ["2001:db8::53", "192.0.2.53"])
    }

    func testManualAndAutomaticLookupDoNotRequireInternet() throws {
        let automatic = try NetworkConfiguration.read()
        XCTAssertEqual(automatic.selectedInterface, automatic.primaryInterface)
        let missing = try NetworkConfiguration.read(selectedInterface: "not an interface")
        XCTAssertEqual(missing.selectedInterface, "not an interface")
        XCTAssertTrue(missing.localIPv4.isEmpty)
        XCTAssertTrue(missing.localIPv6.isEmpty)
        XCTAssertTrue(missing.dnsServers.isEmpty)
        let loopback = try NetworkConfiguration.read(selectedInterface: "lo0")
        XCTAssertTrue(loopback.localIPv4.contains { $0.debugDescription == "127.0.0.1" })
    }
}
