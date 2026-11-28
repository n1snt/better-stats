import Foundation
import XCTest
@testable import MonitoringCore

final class NetworkPreferenceTests: XCTestCase {
    func testNoExternalAccessByDefaultAndWidgetThresholdIsDisplayOnly() {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let original = NetworkPreferences(defaults)
        XCTAssertFalse(original.publicIP)
        XCTAssertEqual(original.probeHost, "")
        XCTAssertEqual(original.probeInterval, .two)
        XCTAssertEqual(original.accounting, .interface)
        XCTAssertNil(original.threshold)
        defaults.set(true, forKey: NetworkPreferences.Key.thresholdOn)
        defaults.set(1, forKey: NetworkPreferences.Key.threshold)
        defaults.set("KB", forKey: NetworkPreferences.Key.thresholdUnit)
        defaults.set("bit", forKey: NetworkPreferences.Key.base)
        defaults.set("MB", forKey: NetworkPreferences.Key.unit)
        defaults.set(1, forKey: NetworkPreferences.Key.interval)
        let prefs = NetworkPreferences(defaults)
        XCTAssertEqual(prefs.probeInterval, .one)
        // Stats main.swift: either direction reaching the threshold activates both widget directions.
        XCTAssertEqual(prefs.widgetRates(upload: 10, download: 999).download, 0)
        XCTAssertEqual(prefs.widgetRates(upload: 10, download: 1000).upload, 10)
        XCTAssertTrue(prefs.widgetRates(upload: .nan, download: 1).upload.isNaN)
        XCTAssertEqual(prefs.speed(125_000), "1.00 Mb/s")
        XCTAssertNil(prefs.speed(-1))
    }

    func testArchiveRequiresTypedValuesAndResetBoundariesUseCalendar() {
        XCTAssertEqual(NetworkPreferences.validates(key: NetworkPreferences.Key.threshold, value: true), false)
        XCTAssertEqual(NetworkPreferences.validates(key: NetworkPreferences.Key.publicIP, value: 1), false)
        XCTAssertEqual(NetworkPreferences.validates(key: NetworkPreferences.Key.interval, value: 7), false)
        XCTAssertNil(NetworkPreferences.validates(key: "unrelated", value: "data"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let dstDay = calendar.date(from: DateComponents(year: 2025, month: 3, day: 9))!
        XCTAssertEqual(NetworkResetPeriod.day.next(after: dstDay, calendar: calendar)?.timeIntervalSince(dstDay), 23 * 3600)
        XCTAssertEqual(NetworkResetPeriod.month.next(after: dstDay, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2025, month: 4, day: 1)))
    }
}
