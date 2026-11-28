import MonitoringCore
@testable import NetworkFeature
import XCTest
@testable import BetterStats

final class NetworkResetTests: XCTestCase {
    func testTemplateUsesWholeTokensAndUnknownIsNotZero() throws {
        var accumulator = NetworkAccumulator()
        let counters = InterfaceCounters(received: 20, sent: 10, bitsPerSecond: 0)
        XCTAssertThrowsError(try accumulator.record(counters, on: "en0", at: 0))
        let sample = try accumulator.record(counters, on: "en0", at: 1_000_000_000).withConnectivity(.unreachable)
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let result = NetworkWidgetText.render("$status $icmp.status $interface.BSDName $wifi.ssid $upload $addr.publicV4",
            options: NetworkPreferences(defaults), sample: sample, config: nil, wifi: nil, publicIP: nil, status: nil, reachable: true)
        XCTAssertEqual(result, "UP DOWN en0 — 0 KB/s —")
    }

    func testDeadlineSurvivesRelaunchAndFailedResetIsRetried() throws {
        let name = UUID().uuidString, now = Date()
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(NetworkResetPeriod.day.rawValue, forKey: NetworkPreferences.Key.reset)
        var policy = NetworkCollectionPolicy(defaults: defaults)
        var count = 0
        try policy.checkReset(now: now) { count += 1 }
        XCTAssertEqual(count, 0)
        let next = try XCTUnwrap(NetworkResetPeriod.day.next(after: now))
        var resumed = NetworkCollectionPolicy(defaults: defaults)
        XCTAssertThrowsError(try resumed.checkReset(now: next) { throw CocoaError(.fileWriteOutOfSpace) })
        try resumed.checkReset(now: next) { count += 1 }
        try resumed.checkReset(now: next.addingTimeInterval(2)) { count += 1 }
        XCTAssertEqual(count, 1)
        defaults.set(NetworkResetPeriod.atStart.rawValue, forKey: NetworkPreferences.Key.reset)
        resumed.configure(NetworkPreferences(defaults))
        try resumed.checkReset(now: now) { count += 1 }
        try resumed.checkReset(now: next) { count += 1 }
        XCTAssertEqual(count, 2)
    }
}
