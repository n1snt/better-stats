import AppKit
import XCTest
@testable import StatsUI

// Modes, defaults, 72%/415-minute preview and hide rules: Stats d57b39db Kit/Widgets/Battery.swift.
final class BatteryWidgetTests: XCTestCase {
    @MainActor func testAddsTimeUntilFullOrHeldAndChangesSizeWithoutAnotherSample() throws {
        let suite = "BatteryWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let widget = MenuBarWidget(module: .battery, defaults: defaults)
        let reading = WidgetMeasurement.battery(.init(level: 0.72, minutes: 415, onBattery: false, charging: true))
        widget.update(reading)
        let plain = widget.intrinsicContentSize.width
        XCTAssertEqual(widget.spokenValue, "72%, Charging")
        defaults.set("timeAndPercentage", forKey: "Battery_battery_additional")
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertGreaterThan(widget.intrinsicContentSize.width, plain)
        XCTAssertEqual(widget.spokenValue, "72%, Time remaining 6:55, Charging")
        defaults.set("long", forKey: "Battery_timeFormat")
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertTrue(widget.spokenValue.contains("6h 55min"))
        for sample in [BatteryWidgetReading(level: 1, onBattery: false, charging: false),
                       BatteryWidgetReading(level: 0.8, onBattery: false, charging: false, held: true)] {
            widget.update(.battery(sample))
            XCTAssertEqual(widget.intrinsicContentSize.width, plain)
            XCTAssertFalse(widget.spokenValue.contains("Time remaining"))
        }
        defaults.set(false, forKey: "Battery_battery_hideAdditionalWhenFull")
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertEqual(widget.spokenValue, "80%, Time remaining Unavailable, Plugged in, not charging")
        defaults.set("innerPercentage", forKey: "Battery_battery_additional")
        defaults.set(true, forKey: "Battery_battery_xlSize")
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertEqual(widget.intrinsicContentSize.width, plain + 4)
        defaults.set(false, forKey: "Battery_battery_chargerInside")
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertGreaterThan(widget.intrinsicContentSize.width, plain + 4)
        widget.update(.battery(.init(level: 0.8, onBattery: true)))
        XCTAssertEqual(widget.intrinsicContentSize.width, plain + 4)
        XCTAssertEqual(widget.spokenValue, "80%, On battery")
    }

    @MainActor func testMissingChargeAndIndependentTimeNeverLookLikeZero() throws {
        let suite = "BatteryWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let widget = MenuBarWidget(module: .battery, defaults: defaults)
        widget.update(.battery(.init(level: .nan, minutes: 10, onBattery: false, charging: nil, text: "custom")))
        XCTAssertEqual(widget.spokenValue, "Unavailable, Plugged in, charging state unavailable")
        widget.setStyle(.batteryDetails)
        XCTAssertEqual(widget.spokenValue, "Unavailable")
        defaults.set("timeAndPercentage", forKey: "Battery_battery_details_mode")
        widget.reloadAppearance()
        XCTAssertEqual(widget.spokenValue, "Time remaining 0:10, Unavailable")
        widget.setStyle(.text)
        XCTAssertEqual(widget.displayText, "custom")
        widget.setStyle(.batteryDetails)
        widget.update(.battery(.init(level: 0.5, minutes: -1)))
        XCTAssertEqual(widget.spokenValue, "50%")
        defaults.set("time", forKey: "Battery_battery_details_mode")
        widget.reloadAppearance()
        XCTAssertEqual(widget.spokenValue, "Time remaining Unavailable")
        widget.setStyle(.battery)
        XCTAssertEqual(widget.spokenValue, "50%, Power source unavailable")
        XCTAssertFalse(widget.update(.battery(.init(level: 0.5, minutes: -1, onBattery: true, charging: true))))
        widget.update(nil)
        XCTAssertEqual(widget.spokenValue, "Unavailable")
    }

    @MainActor func testLegacyOptionsUntilAnExplicitModeIsChosen() throws {
        let suite = "BatteryWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "Battery_battery_showPercentage")
        defaults.set(true, forKey: "Battery_battery_details_showDetails")
        XCTAssertEqual(BatteryWidgetOptions(.battery, in: defaults)?.info, .percentage)
        XCTAssertEqual(BatteryWidgetOptions(.batteryDetails, in: defaults)?.info, .percentageAndTime)
        defaults.set("none", forKey: "Battery_battery_additional")
        XCTAssertEqual(BatteryWidgetOptions(.battery, in: defaults)?.info, BatteryWidgetOptions.Info.none)
    }
}
