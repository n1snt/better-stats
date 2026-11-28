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
}
