import Foundation
import IOKit.ps
import MonitoringCore
import XCTest
@testable import BetterStats

final class BatteryModuleTests: XCTestCase {
    func testLiveReaderDoesNotRequestPopupRowsWhenClosed() throws {
        let domain = UUID().uuidString, defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(["Top processes"], forKey: Metric.battery.hiddenSectionsKey)
        let reader = BatteryReader(defaults: defaults)
        guard let closed = try? reader.read(details: false) else { throw XCTSkip("No internal battery on this Mac.") }
        XCTAssertTrue(closed.sections.isEmpty)
        if let level = closed.fraction { XCTAssertTrue((0...1).contains(level)) }
        let open = try reader.read(details: true)
        XCTAssertTrue(open.sections.contains { $0.title == "Battery" })
        XCTAssertFalse(open.sections.contains { $0.title == "Top processes" })
    }

    // IOPSKeys.h defines Current/Max Capacity in matching units; time is in minutes.
    // Text examples and long/short rendering follow Stats Battery/settings.swift and Kit/extensions.swift.
    func testChargeIsNotAssumedToBeOnAPercentScale() {
        let charge = BatteryCharge([kIOPSCurrentCapacityKey: 4_350, kIOPSMaxCapacityKey: 5_800,
                                    kIOPSPowerSourceStateKey: kIOPMBatteryPowerKey, kIOPSIsChargingKey: false,
                                    kIOPSTimeToEmptyKey: 125])
        XCTAssertEqual(charge.fraction, 0.75)
        XCTAssertEqual(charge.onBattery, true)
        XCTAssertEqual(charge.charging, false)
        XCTAssertEqual(charge.time(short: true), "2:05")
        XCTAssertEqual(charge.time(short: false), "2h 05min")
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let display = BatteryDisplay(charge: charge, ups: nil, defaults: defaults)
        XCTAssertEqual(display.text("$battery.level - $battery.status ($time.remaining)"),
                       "\(0.75.formatted(.percent)) - On battery (2:05)")
        XCTAssertEqual(display.text("$ups.name / $adapter.power"), "— / —")
    }

    func testUnavailableIsNeverAnEmptyBattery() {
        for raw in [true, -1, 101, "0", Double.nan] as [Any] {
            XCTAssertNil(BatteryPlatform.fraction([kIOPSCurrentCapacityKey: raw, kIOPSMaxCapacityKey: 100]))
        }
        XCTAssertEqual(BatteryPlatform.fraction([kIOPSCurrentCapacityKey: 0, kIOPSMaxCapacityKey: 100]), 0)
        XCTAssertNil(BatteryPlatform.fraction([kIOPSCurrentCapacityKey: 0]))
        let charge = BatteryCharge([kIOPSTimeToEmptyKey: -1])
        XCTAssertNil(charge.percent)
        XCTAssertNil(charge.charging)
        XCTAssertNil(charge.status)
        XCTAssertNil(charge.time(short: true))
        let held = BatteryCharge([kIOPSPowerSourceStateKey: kIOPMACPowerKey, "Optimized Battery Charging Engaged": 1])
        XCTAssertEqual(held.status, "On hold")
    }

    func testEnergyRequiresSameProcessMonotonicCountersAndElapsedTime() {
        typealias C = BatteryEnergyProcesses.Counter
        let first = C(start: 10, nanojoules: 1)
        XCTAssertEqual(C(start: 10, nanojoules: 4_000_000_001).watts(since: first, seconds: 2), 2)
        XCTAssertNil(C(start: 11, nanojoules: 3).watts(since: first, seconds: 1))
        XCTAssertNil(C(start: 10, nanojoules: 0).watts(since: first, seconds: 1))
        XCTAssertNil(first.watts(since: first, seconds: 0))
    }

    func testPreferencesKeepTypes() {
        XCTAssertEqual(BatteryPreferences.validates(key: "Battery_processes", value: false), false)
        XCTAssertEqual(BatteryPreferences.validates(key: "Battery_timeFormat", value: "short"), true)
        XCTAssertEqual(BatteryPreferences.validates(key: "ble_test", value: true), true)
        XCTAssertEqual(BatteryPreferences.validates(key: "ble_test", value: 1), false)
        XCTAssertNil(BatteryPreferences.validates(key: "ble_test_notification", value: "0.2"))
    }
}
