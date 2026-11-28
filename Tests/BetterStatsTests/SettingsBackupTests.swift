import Foundation
import Testing
@testable import BetterStats

// Stats d57b39d has no settings-backup tests. Keys/values follow MonitorPreferences,
// PopupUnits, AlertMonitor and StatsUI's widget choices. Never read or write UserDefaults here.
@MainActor
struct SettingsBackupTests {
    private let localOnly: [String: Any] = [
        "NSWindow Frame BetterStatsSettings": "private layout", "StartAtLogin": true,
        "Network_uploadTotal": 1234, "GitHubToken": "test-only", "futureSetting": [1, 2]
    ]

    @Test func roundTripReplacesOnlySupportedSettings() throws {
        let saved: [String: Any] = [
            "temperature_units": "fahrenheit", "update-interval": "weekly", "combinedModules": true,
            "dockIcon": false, "pause": true, "Network_interface": "en7", "Network_base": "bit",
            "CPU_updateInterval": 5, "RAM_processes": 0, "Sensors_sensor": "Tp09",
            "RAM_widgetColor": "pressure", "CPU_widget": "line_chart", "Network_chartHistory": 360,
            "CPU_notifications_totalLoad_value": 88, "CPU_notifications_totalLoad_state": true,
            "RAM_notifications_totalUsage": "0.87", "sensor_TC0P_notification": "90",
            "sensor_F0Ac_notification": "0.5", "sensor_Average CPU_notification": ""
        ]
        let source = saved.merging(localOnly) { _, new in new }
        let data = try SettingsArchive.export(source)
        let archive = try SettingsArchive(data)
        #expect(NSDictionary(dictionary: archive.replacingSettings(in: [:])).isEqual(to: saved))
        var destination = localOnly
        destination["RAM_state"] = false  // Missing in the backup: restore the app default.
        #expect(NSDictionary(dictionary: archive.replacingSettings(in: destination)).isEqual(to: source))
        #expect(NSDictionary(dictionary: SettingsArchive.reset(source)).isEqual(to: localOnly))
    }

    private func fixture(_ settings: [String: Any], version: Any = 1, format: String = "BetterStats.settings") throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: [
            "format": format, "version": version, "settings": settings
        ], format: .xml, options: 0)
    }

    @Test func invalidBackupCannotPartiallyApplyOrInject() throws {
        let invalid: [(String, Any)] = [
            ("CPU_updateInterval", true), ("CPU_updateInterval", 2.0), ("CPU_updateInterval", "2"),
            ("CPU_updateInterval", 7), ("RAM_processes", -1), ("CPU_state", 1),
            ("Network_widget", "line_chart"), ("CPU_widgetColor", "pressure"), ("Network_chartHistory", 1025),
            ("Sensors_sensor", "broken\nkey"), ("Network_interface", ""), ("Network_interface", "not/an/if"),
            ("temperature_units", "kelvin"),
            ("CPU_notifications_totalLoad_value", 101), ("sensor_F0Ac_notification", "0.52"),
            ("sensor_TC0P_notification", "0.5"), ("sensor_Token_notification", "private"),
            ("pause", ["a": true]), ("NSGlobalDomain", ["AppleInterfaceStyle": "Dark"]),
            ("StartAtLogin", true), ("GitHubToken", "test-only")
        ]
        for (key, value) in invalid {
            let data = try fixture(["RAM_state": false, key: value])
            var destination: [String: Any] = ["RAM_state": true]
            #expect(throws: Error.self) {
                destination = try SettingsArchive(data).replacingSettings(in: destination)
            }
            #expect(NSDictionary(dictionary: destination).isEqual(to: ["RAM_state": true]))
        }
    }

    @Test func rejectsInvalidEnvelopeAndCorruptPreferences() throws {
        for version: Any in [true as Any, 1.0, 2, "1"] {
            let data = try fixture([:], version: version)
            #expect(throws: Error.self) { try SettingsArchive(data) }
        }
        let foreign = try fixture([:], format: "AnotherApp.settings")
        for data in [foreign, Data("not a plist".utf8), Data(count: SettingsArchive.byteLimit + 1)] {
            #expect(throws: Error.self) { try SettingsArchive(data) }
        }
        #expect(throws: Error.self) { try SettingsArchive.export(["CPU_updateInterval": false]) }
    }
}
