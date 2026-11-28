import AlertFeature
import Foundation
import XCTest

@MainActor
private final class Recorder: AlertDelivery {
    var shown: [String] = []
    var cleared: [String] = []
    func show(id: String, title: String, subtitle: String) { shown.append("\(title): \(subtitle)") }
    func clear(id: String) { cleared.append(id) }
}

final class AlertMonitorTests: XCTestCase {
    @MainActor
    private func fixture(_ body: (UserDefaults, Recorder, AlertMonitor) -> Void) throws {
        let suite = "tests.betterstats.alerts.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let delivery = Recorder()
        body(defaults, delivery, AlertMonitor(defaults: defaults, delivery: delivery))
    }

    // Stats Kit/module/notifications.swift: equality counts, two consecutive, clear strictly below.
    @MainActor
    func testCPUThresholdAndRearm() throws {
        try fixture { _, delivery, monitor in
            for _ in 0..<2 { monitor.observe(.cpuTotal, value: 0.80) }
            XCTAssertTrue(delivery.shown.isEmpty)
            monitor.configure(.cpuTotal, setting: .init(enabled: true, level: 75))
            for value in [0.80, .nan, 0.75] { monitor.observe(.cpuTotal, value: value) }
            XCTAssertTrue(delivery.shown.isEmpty)
            for value in [0.75, 0.90, .infinity, 0.80] { monitor.observe(.cpuTotal, value: value) }
            XCTAssertEqual(delivery.shown, ["CPU usage threshold: Total load: 75%"])
            monitor.observe(.cpuTotal, value: 0.70)
            XCTAssertEqual(delivery.cleared.count, 1)
            for _ in 0..<2 { monitor.observe(.cpuTotal, value: 0.80) }
            XCTAssertEqual(delivery.shown.count, 2)
            monitor.configure(.cpuTotal, setting: .init(enabled: false, level: 75))
            XCTAssertEqual(delivery.cleared.count, 2)
        }
    }

    @MainActor
    func testRAMFreeFallsAndRearmsAboveThreshold() throws {
        try fixture { defaults, delivery, monitor in
            defaults.set("0.25", forKey: "RAM_notifications_free")
            for value in [0.25, 0.24, 0.20, -1.0] { monitor.observe(.ramFree, value: value) }
            XCTAssertEqual(delivery.shown.count, 1)
            XCTAssertTrue(delivery.cleared.isEmpty)
            monitor.observe(.ramFree, value: 0.26)
            XCTAssertEqual(delivery.cleared.count, 1)
        }
    }

    @MainActor
    func testIndependentSensorThresholdsAndSavedUnits() throws {
        try fixture { defaults, delivery, monitor in
            monitor.configure(.temperature("TC0P"), setting: .init(enabled: true, level: 90))
            monitor.configure(.fan("F0Ac"), setting: .init(enabled: true, level: 50))
            XCTAssertEqual(defaults.string(forKey: "sensor_TC0P_notification"), "90")
            XCTAssertEqual(defaults.string(forKey: "sensor_F0Ac_notification"), "0.5")
            let restored = AlertMonitor(defaults: defaults, delivery: delivery)
            restored.observe(.temperature("TC0P"), value: 90, name: "CPU")
            restored.observe(.fan("F0Ac"), value: 0.50, name: "Fan")
            XCTAssertTrue(delivery.shown.isEmpty)
            restored.observe(.temperature("TC0P"), value: 93, name: "CPU")
            restored.observe(.fan("F0Ac"), value: 0.51, name: "Fan")
            XCTAssertEqual(delivery.shown, ["Sensor threshold: CPU: 93 °C", "Sensor threshold: Fan: 51%"])
        }
    }

    @MainActor
    func testInterfaceBaselineAndChanges() throws {
        try fixture { _, delivery, monitor in
            monitor.setInterfaceEnabled(true)
            for name in ["en0", "en0", nil, "", "en1", "en1"] { monitor.observeInterface(name) }
            XCTAssertEqual(delivery.shown, ["Network interface changed: en1"])
            monitor.setInterfaceEnabled(false)
            monitor.observeInterface("en0")
            XCTAssertEqual(delivery.shown.count, 1)
        }
    }

    @MainActor
    func testInvalidSavedThresholdIsNotAnEnabledZero() throws {
        try fixture { defaults, delivery, monitor in
            defaults.set(true, forKey: "CPU_notifications_totalLoad_state")
            defaults.set("bad", forKey: "CPU_notifications_totalLoad_value")
            XCTAssertFalse(monitor.setting(for: .cpuTotal).enabled)
            for _ in 0..<2 { monitor.observe(.cpuTotal, value: 1) }
            XCTAssertTrue(delivery.shown.isEmpty)
        }
    }

    // Stats Modules/{GPU,Disk,RAM,Battery,Bluetooth}/notifications.swift preference names and polarities.
    @MainActor
    func testModuleThresholdsAndLegacySettings() throws {
        try fixture { defaults, delivery, monitor in
            defaults.set("0.875", forKey: "RAM_notifications_totalUsage")
            XCTAssertEqual(monitor.setting(for: .ramUsed), .init(enabled: true, level: 87))
            defaults.set("0.85", forKey: "Disk_notificationLevel")
            defaults.set("warning", forKey: "RAM_notifications_pressure")
            defaults.set("0.2", forKey: "Battery_lowLevelNotification")
            let cases: [(AlertMetric, String, Double, Double)] = [
                (.diskUsed, "Disk utilization", 0.85, 0.84), (.ramPressure, "Warning", 2, 1),
                (.batteryLow, "Low battery", 0.2, 0.21),
                (.bluetoothBattery("test"), "Bluetooth", 0.2, 0.21), (.batteryHigh, "High battery", 0.8, 0.79),
                (.gpuUsage, "GPU usage", 0.75, 0.74)
            ]
            monitor.configure(.bluetoothBattery("test"), setting: .init(enabled: true, level: 20))
            monitor.configure(.batteryHigh, setting: .init(enabled: true, level: 80))
            monitor.configure(.gpuUsage, setting: .init(enabled: true, level: 75))
            for (index, item) in cases.enumerated() {
                let (key, expected, hit, safe) = item
                for value in [hit, .nan, hit] { monitor.observe(key, value: value) }
                XCTAssertEqual(delivery.shown.count, index)
                monitor.observe(key, value: hit)
                XCTAssertTrue(delivery.shown.last?.contains(expected) == true)
                monitor.observe(key, value: safe)
                XCTAssertEqual(delivery.cleared.count, index + 1)
            }
            XCTAssertEqual(defaults.string(forKey: "ble_test_notification"), "0.2")
            monitor.configure(.ramPressure, setting: .init(enabled: true, level: 4))
            XCTAssertEqual(defaults.string(forKey: "RAM_notifications_pressure_value"), "critical")
            monitor.observe(.ramPressure, value: 2)
            monitor.observe(.ramPressure, value: 2)
            XCTAssertEqual(delivery.shown.count, cases.count)
            defaults.set(false, forKey: "GPU_notifications_usage_state")
            monitor.reload()
            XCTAssertFalse(monitor.setting(for: .gpuUsage).enabled)
        }
    }

    // Stats Net: interface changes immediately; local IP needs 3 readings, connectivity is configurable.
    @MainActor
    func testNetworkChangesRequireConfirmedNewValueAndSkipMissingBaseline() throws {
        try fixture { defaults, delivery, monitor in
            monitor.configure(.networkLocalIP, setting: .init(enabled: true, level: 1))
            for address in [nil, "192.0.2.1", "192.0.2.2", nil, "192.0.2.3", "192.0.2.2", "192.0.2.2"] {
                monitor.observeLocalIP(address)
            }
            XCTAssertTrue(delivery.shown.isEmpty)
            monitor.observeLocalIP("192.0.2.2")
            XCTAssertEqual(delivery.shown, ["Local IP changed: 192.0.2.2"])
            monitor.configure(.networkConnection, setting: .init(enabled: true, level: 2))
            XCTAssertEqual(defaults.integer(forKey: "Network_notifications_connection_threshold"), 2)
            for reachable in [true, false, nil, false] { monitor.observeConnectivity(reachable) }
            XCTAssertEqual(delivery.shown.count, 1)
            monitor.observeConnectivity(false)
            XCTAssertEqual(delivery.shown.count, 2)
            monitor.reset(.networkConnection)
            monitor.observeConnectivity(true)
            XCTAssertEqual(delivery.shown.count, 2)
        }
    }

    // Stats Modules/RAM/notifications.swift and Kit/helpers.swift: compare used swap in decimal units.
    @MainActor
    func testSwapSettingsUnitsAndCrossings() throws {
        try fixture { defaults, delivery, monitor in
            XCTAssertEqual(monitor.setting(for: .ramSwap), .init(enabled: false, level: 1, swapUnit: .GB))
            let units: [(SwapSizeUnit, Int64)] = [(.byte, 1), (.KB, 1_000), (.MB, 1_000_000),
                                                  (.GB, 1_000_000_000), (.TB, 1_000_000_000_000)]
            for (index, item) in units.enumerated() {
                let (unit, scale) = item
                let expected = AlertSetting(enabled: true, level: 1024, swapUnit: unit)
                XCTAssertTrue(monitor.configure(.ramSwap, setting: expected))
                XCTAssertEqual(defaults.string(forKey: "RAM_notifications_swap_unit"), unit.rawValue)
                XCTAssertEqual(defaults.integer(forKey: "RAM_notifications_swap_value"), 1024)
                XCTAssertTrue(defaults.bool(forKey: "RAM_notifications_swap_state"))
                monitor.reload()
                XCTAssertEqual(monitor.setting(for: .ramSwap), expected)
                let point = 1024 * scale
                for bytes in [point, point - 1, point, -1, point, nil, point] { monitor.observeSwap(usedBytes: bytes) }
                XCTAssertEqual(delivery.shown.count, index)
                monitor.observeSwap(usedBytes: point)
                monitor.observeSwap(usedBytes: nil)
                XCTAssertEqual(delivery.shown.count, index + 1)
                XCTAssertEqual(delivery.cleared.count, index)
                monitor.observeSwap(usedBytes: point - 1)
                XCTAssertEqual(delivery.cleared.count, index + 1)
            }
            XCTAssertFalse(monitor.configure(.ramSwap, setting: .init(enabled: true, level: 1)))
            XCTAssertFalse(monitor.configure(.ramSwap, setting: .init(enabled: true, level: 1025, swapUnit: .byte)))
        }
    }

    @MainActor
    func testSwapLegacyAndMalformedPreferences() throws {
        try fixture { defaults, delivery, monitor in
            defaults.set("2048", forKey: "RAM_notifications_swap")
            XCTAssertEqual(monitor.setting(for: .ramSwap), .init(enabled: true, level: 1, swapUnit: .GB))
            defaults.set("broken", forKey: "RAM_notifications_swap_unit")
            monitor.reload()
            XCTAssertFalse(monitor.setting(for: .ramSwap).enabled)
            for _ in 0..<2 { monitor.observeSwap(usedBytes: Int64.max) }
            XCTAssertTrue(delivery.shown.isEmpty)
            XCTAssertEqual(AlertMetric.preferenceRule(for: "RAM_notifications_swap_unit")?("TB"), true)
            XCTAssertEqual(AlertMetric.preferenceRule(for: "RAM_notifications_swap_unit")?("broken"), false)
            XCTAssertEqual(AlertMetric.preferenceRule(for: "RAM_notifications_swap_value")?(1024), true)
            XCTAssertEqual(AlertMetric.preferenceRule(for: "RAM_notifications_swap_value")?(false), false)
            XCTAssertEqual(AlertMetric.preferenceRule(for: "RAM_notifications_swap")?("2048"), true)
        }
    }
}
