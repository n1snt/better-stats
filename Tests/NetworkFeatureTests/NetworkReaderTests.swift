import XCTest
@testable import NetworkFeature

// Synthetic absolute byte counters; expected deltas follow Stats d57b39db,
// Modules/Net/readers.swift:282–338. Times are monotonic nanoseconds.
final class NetworkReaderTests: XCTestCase {
    private func counters(_ received: UInt64, _ sent: UInt64, speed: UInt64 = 0) -> InterfaceCounters {
        InterfaceCounters(received: received, sent: sent, bitsPerSecond: speed)
    }

    func testFirstReadZeroBaselineElapsedRateAndTotals() throws {
        var traffic = NetworkAccumulator()
        let large: UInt64 = 1 << 45
        XCTAssertThrowsError(try traffic.record(counters(large, 0), on: "en0", at: 0)) {
            XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline)
        }
        let active = try traffic.record(counters(large + 9, 2), on: "en0", at: 2_000_000_000)
        XCTAssertEqual(active.receivedBytesPerSecond, 4.5)
        XCTAssertEqual(active.sentBytesPerSecond, 1)
        XCTAssertEqual(active.totalReceivedBytes, 9)
        XCTAssertEqual(active.totalSentBytes, 2)
        let idle = try traffic.record(counters(large + 9, 2), on: "en0", at: 3_000_000_000)
        XCTAssertEqual(idle.receivedBytesPerSecond, 0)
        XCTAssertEqual(idle.sentBytesPerSecond, 0)
        XCTAssertEqual(idle.totalReceivedBytes, 9)
    }

    func testRegressionsJumpsAndInvalidTimeAreGaps() throws {
        var traffic = NetworkAccumulator()
        XCTAssertThrowsError(try traffic.record(counters(100, 100), on: "en0", at: 0))
        XCTAssertThrowsError(try traffic.record(counters(10, 200), on: "en0", at: 1_000_000_000))
        // 8 bits/sec with 50% headroom cannot carry 2 bytes in 1 second.
        XCTAssertThrowsError(try traffic.record(counters(12, 200, speed: 8), on: "en0", at: 2_000_000_000))
        XCTAssertThrowsError(try traffic.record(counters(12, 201), on: "en0", at: 2_000_000_000))
        XCTAssertThrowsError(try traffic.record(counters(20_000_000_000, 201), on: "en0", at: 3_000_000_000))
        let recovered = try traffic.record(counters(20_000_000_001, 203), on: "en0", at: 4_000_000_000)
        XCTAssertEqual(recovered.totalReceivedBytes, 1)
        XCTAssertEqual(recovered.totalSentBytes, 2)
    }

    func testWakeOrSwitchDoesNotAttributeOldCountersToNewInterval() throws {
        var traffic = NetworkAccumulator()
        XCTAssertThrowsError(try traffic.record(counters(10, 20), on: "en0", at: 0))
        _ = try traffic.record(counters(15, 25), on: "en0", at: 1_000_000_000)
        traffic.invalidate()
        XCTAssertThrowsError(try traffic.record(counters(500, 200), on: "en1", at: 2_000_000_000)) {
            XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline)
        }
        let next = try traffic.record(counters(501, 205), on: "en1", at: 3_000_000_000)
        XCTAssertEqual(next.totalReceivedBytes, 6)
        XCTAssertEqual(next.totalSentBytes, 10)
    }

    func testManualLoopbackSelectionFailureRecoveryAndReset() throws {
        let reader = try NetworkReader()
        reader.selectInterface("lo0")
        XCTAssertThrowsError(try reader.read()) { XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline) }
        reader.selectInterface("lo0\u{0}typo")
        XCTAssertThrowsError(try reader.read()) { XCTAssertEqual($0 as? NetworkReadError, .interfaceUnavailable) }
        reader.selectInterface("lo0")
        XCTAssertThrowsError(try reader.read()) { XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline) }
        reader.invalidateBaseline()
        XCTAssertThrowsError(try reader.read()) { XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline) }
        try reader.resetTotals()
        XCTAssertThrowsError(try reader.read()) { XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline) }
    }

    // Same service-order and VPN-prefix rules as UsageReader.primaryInterface.
    func testTunnelUsesFirstRoutedPhysicalServiceOrFallback() {
        var config: [String: [String: Any]] = [
            "State:/Network/Global/IPv4": ["PrimaryInterface": "utun3"],
            "Setup:/Network/Global/IPv4": ["ServiceOrder": ["vpn", "offline", "lan"]],
            "State:/Network/Service/vpn/IPv4": ["InterfaceName": "utun3", "Router": "192.0.2.1"],
            "State:/Network/Service/offline/IPv4": ["InterfaceName": "en1"],
            "State:/Network/Service/lan/IPv4": ["InterfaceName": "en4", "Router": "192.0.2.2"]
        ]
        XCTAssertEqual(NetworkInterface.primary(dictionary: { config[$0] }, physicalFallback: { "en9" }), "en4")
        config["State:/Network/Service/lan/IPv4"] = nil
        XCTAssertEqual(NetworkInterface.primary(dictionary: { config[$0] }, physicalFallback: { "en9" }), "en9")
        XCTAssertEqual(NetworkInterface.primary(dictionary: { config[$0] }, physicalFallback: { nil }), "utun3")
        config["State:/Network/Global/IPv4"] = nil
        XCTAssertNil(NetworkInterface.primary(dictionary: { config[$0] }, physicalFallback: { "en9" }))
    }
}
