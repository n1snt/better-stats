import AlertFeature
import Darwin
import Foundation
import Testing
@testable import BetterStats
@testable import RAMFeature

@MainActor
private final class NotificationRecorder: AlertDelivery {
    var shown: [String] = []
    var cleared: [String] = []
    func show(id: String, title: String, subtitle: String) { shown.append(id) }
    func clear(id: String) { cleared.append(id) }
}

@MainActor
struct AppNotificationTests {
    @Test func swapUsesKernelUsedBytesRatherThanCapacityOrSwapActivity() throws {
        let suite = "BetterStats.AlertRouting.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "RAM_notifications_swap_state")
        defaults.set(1, forKey: "RAM_notifications_swap_value")
        defaults.set("MB", forKey: "RAM_notifications_swap_unit")
        let delivery = NotificationRecorder()
        let app = AppAlerts(defaults: defaults, delivery: delivery)
        var vm = vm_statistics64()
        vm.swapins = 9_000_000
        func sample(used: UInt64?) throws {
            let swap = used.flatMap { used in
                var raw = xsw_usage()
                raw.xsu_total = 2_000_000; raw.xsu_used = used; raw.xsu_avail = raw.xsu_total - used
                return RAMSwap(raw)
            }
            let ram = try RAMSample(total: 1_048_576, pageSize: 4096, vm: vm, swap: swap, pressure: nil, memoryLevel: nil)
            app.observe(.ram(ram))
        }
        for used: UInt64? in [0, 999_999, 1_000_000, nil, 1_000_000] { try sample(used: used) }
        #expect(delivery.shown.isEmpty)
        try sample(used: 1_000_000)
        #expect(delivery.shown == ["RAM_notifications_swap"])
    }

    // Stats Modules/{Battery,Bluetooth}/notifications.swift: qualify charge by source and alert per device.
    @Test func batterySourcesAndDeviceFractionsReachTheObserver() throws {
        let suite = "BetterStats.AlertRouting.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("0.2", forKey: "Battery_notifications_low")
        defaults.set("0.8", forKey: "Battery_notifications_high")
        defaults.set("0.15", forKey: "ble_00:AA:BB:CC:DD:EE_notification")
        let delivery = NotificationRecorder()
        let app = AppAlerts(defaults: defaults, delivery: delivery)
        func battery(_ level: Double?, onBattery: Bool?, charging: Bool?) {
            app.observe(.module(.init(metric: .battery, fraction: level, isBatteryPowered: onBattery, isCharging: charging)))
        }
        for _ in 0..<2 { battery(0.05, onBattery: nil, charging: false); battery(0.91, onBattery: true, charging: true) }
        #expect(delivery.shown.isEmpty)
        for _ in 0..<2 { battery(0.2, onBattery: true, charging: false) }
        battery(nil, onBattery: nil, charging: nil)
        #expect(delivery.cleared.isEmpty)
        for _ in 0..<2 { battery(0.82, onBattery: false, charging: true) }
        #expect(delivery.shown == ["Battery_notifications_low", "Battery_notifications_high"])
        #expect(delivery.cleared == ["Battery_notifications_low"])

        let id = "00-aa-bb-cc-dd-ee"
        func devices(_ level: Double?) -> MetricReading {
            .module(.init(metric: .bluetooth, bluetoothDevices: [.init(id: id, name: "Headset", fraction: level),
                                                                 .init(id: "unknown", name: "Speaker", fraction: nil)]))
        }
        #expect(app.observe(devices(0.15)))
        #expect(!app.observe(devices(0.14)))
        #expect(app.notificationSettings[.bluetooth]?.map(\.title) == ["Headset"])
        #expect(delivery.shown.last == "ble_\(id)_notification")
        app.observe(devices(nil))
        #expect(delivery.cleared.count == 1)
        app.observe(.module(.init(metric: .bluetooth)))
        #expect(delivery.cleared.last == "ble_\(id)_notification")
    }

    @Test func restoreRebuildsSensorDemandAndOnlyValidLevelsCreateDemand() throws {
        let suite = "BetterStats.AlertRouting.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("0.5", forKey: "sensor_F0Ac_notification")
        defaults.set("0.5", forKey: "sensor_TC0P_notification")
        let app = AppAlerts(defaults: defaults, delivery: NotificationRecorder())
        #expect(app.sensorKeys == ["F0Ac"])
        defaults.removeObject(forKey: "sensor_F0Ac_notification")
        defaults.set("85", forKey: "sensor_Average CPU_notification")
        app.reload()
        #expect(app.sensorKeys == ["Average CPU"])
        app.set(.temperature("Average CPU"), setting: .init(enabled: false, level: 85))
        #expect(app.sensorKeys.isEmpty)
    }
}
