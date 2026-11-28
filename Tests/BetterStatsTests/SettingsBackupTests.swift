import Foundation
import MonitoringCore
import Testing
@testable import BetterStats

// Stats d57b39d has no settings-backup tests. Keys/values follow MonitorPreferences,
// PopupUnits, AlertMonitor and StatsUI's widget choices. Never read or write UserDefaults here.
@MainActor
struct SettingsBackupTests {
    private let localOnly: [String: Any] = [
        "NSWindow Frame BetterStatsSettings": "private layout", "StartAtLogin": true,
        "Network_uploadTotal": 1234, "GitHubToken": "test-only", "futureSetting": [1, 2],
        "Network_usageReset_next": 1234.5, "BetterStats.networkResetPeriod": "Once per day"
    ]

    @Test func roundTripReplacesOnlySupportedSettings() throws {
        let saved: [String: Any] = [
            "temperature_units": "fahrenheit", "update-interval": "weekly", "combinedModules": true,
            "dockIcon": false, "pause": true, "Network_interface": "en7", "Network_base": "bit",
            "CPU_updateInterval": 5, "RAM_processes": 0, "Sensors_sensor": "Tp09",
             "RAM_widgetColor": "pressure", "CPU_widget": "line_chart", "Network_chartHistory": 360,
            "CPU_activeStyles": ["icon", "mini", "line_chart"],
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

    // Style keys from Modules/{CPU,GPU,RAM,Disk,Sensors,Net,Battery,Bluetooth,Clock}/config.plist at d57b39d.
    @Test func orderedWidgetChoicesForEveryModuleRoundTripWithoutDroppingLegacyChoices() throws {
        let ordered: [String: [String]] = [
            "CPU": ["tachometer", "mini"], "GPU": ["text", "line_chart"], "RAM": ["memory", "state"],
            "Disk": ["network_chart", "pie_chart"], "Sensors": ["sensors", "bar_chart"],
            "Network": ["text", "speed"], "Battery": ["battery_details", "battery"],
            "Bluetooth": ["icon", "sensors"], "Clock": ["sensors", "label"]
        ]
        var domain: [String: Any] = [:]
        for (key, styles) in ordered {
            domain[key + "_activeStyles"] = styles
            domain[key + "_widget"] = styles[0]
        }
        let restored = try SettingsArchive(SettingsArchive.export(domain)).replacingSettings(in: [:])
        #expect(NSDictionary(dictionary: restored).isEqual(to: domain))
    }

    @Test func roundTripsModulePreferences() throws {
        let clock = try JSONEncoder().encode([SavedClock.local])
        let settings: [String: Any] = [
            "Clock_list": clock, "Clock_ntpSync": false, "Clock_calendar": true, "Clock_calendarWeekNumbers": true,
            "Clock_hiddenPopupSections": ["Calendar"], "GPU_hiddenPopupSections": [] as [String],
            "CPU_popup_keyboardShortcut": [59, 55, 8], "GPU_popup_openPinned": true,
            "RAM_lineChartFixedScale": 75, "Network_chartScale": "fixed", "Network_chartFixedScale": 4,
            "Network_chartFixedScaleSize": "MB", "Network_reverseOrder": true, "RAM_lineChartHistory": 180,
            "Disk_writeColor": "secondRed", "RAM_freeColor": "monochrome", "CPU_userColor": "secondBlue",
            "CPU_usagePerCore": true, "CPU_clustersGroup": false, "RAM_splitValue": true, "Sensors_sensors_singleRow": false,
            "RAM_textWidgetValue": "$mem.used/$mem.total", "Disk_base": "bit", "Disk_speedUnit": "MB",
            "CPU_pCoresColor": "indigo", "CombinedModules_popup": true, "CombinedModules_order": ["Disk", "CPU"],
            "CombinedModules_spacing": 2, "CombinedModules_separator": true, "CombinedModules_modifier": "optionShift",
            "RAM_memory_widgetInk": "pressure", "CPU_icon_widgetInk": "",
            "GPU_line_chart_historyCount": 30, "Network_network_chart_uploadColor": "green",
            "Network_network_chart_scale": "square",
            "Sensors_unknown": true, "Sensors_hid": false, "Sensors_fanValue": "rpm",
            "sensor_Tp09": true, "sensor_Tp09_popup": false, "sensor_Tp09_chart": true,
            "GPU_processes": 0, "GPU_updateTopInterval": 10, "Battery_processes": 3, "Network_processes": 15,
            "GPU_gpu": "IOService:/Example", "GPU_showType": false, "Disk_disk": "",
            "Disk_SMART": true, "Disk_ATASMART": false, "Disk_updateSMARTInterval": 300, "Disk_removable": false,
            "Disk_textWidgetValue": "$capacity.used", "Battery_timeFormat": "long", "Battery_textWidgetValue": "$battery.power",
            "ble_aa-bb-cc-dd-ee-ff": true,
            "Network_reader": "interface", "Network_usageReset": "Once per month", "Network_publicIP": false,
            "Network_widgetActivationThresholdState": true, "Network_widgetActivationThreshold": 1,
            "Network_widgetActivationThresholdSize": "KB", "Network_connectivityMode": "http",
            "Network_ICMPHost": "", "Network_HTTPHost": "https://example.org", "Network_updateICMPInterval": 60,
            "Network_VPNMode": true, "Network_textWidgetValue": "$addr.public",
            "GPU_notifications_usage_state": true, "Disk_notifications_utilization_value": 95,
            "RAM_notifications_pressure_value": "critical", "Network_notifications_connection_threshold": 4,
            "RAM_notifications_swap_value": 1, "RAM_notifications_swap_unit": "GB",
            "Battery_notifications_low": "0.2", "ble_AA-BB-CC-DD-EE-FF_notification": "0.2"
        ]
        let archive = try SettingsArchive(SettingsArchive.export(settings))
        #expect(NSDictionary(dictionary: archive.replacingSettings(in: [:])).isEqual(to: settings))
    }

    @Test func invalidBackupCannotPartiallyApplyOrInject() throws {
        let invalid: [(String, Any)] = [
            ("CPU_updateInterval", true), ("CPU_updateInterval", 2.0), ("CPU_updateInterval", "2"),
            ("CPU_updateInterval", 7), ("RAM_processes", -1), ("CPU_state", 1),
            ("Network_widget", "line_chart"), ("CPU_widgetColor", "pressure"), ("Network_chartHistory", 1025),
            ("CPU_activeStyles", "mini"), ("CPU_activeStyles", [] as [String]),
            ("CPU_activeStyles", ["mini", "mini"]), ("CPU_activeStyles", ["mini", "speed"]),
            ("CPU_activeStyles", ["mini", 1] as [Any]), ("CPU_activeStyles", Array(repeating: "mini", count: 128)),
            ("Metric_activeStyles", ["mini"]),
            ("CombinedModules_spacing", true), ("CombinedModules_order", ["Disk", "Disk"]),
            ("RAM_hiddenPopupSections", ["Clocks"]), ("Clock_hiddenPopupSections", ["Calendar", "Calendar"]),
            ("CPU_popup_keyboardShortcut", [true, 8] as [Any]), ("CPU_popup_keyboardShortcut", [55.0, 8.0]),
            ("CPU_popup_keyboardShortcut", [55, 55, 8]), ("CPU_popup_keyboardShortcut", [8]),
            ("RAM_lineChartFixedScale", 101), ("Network_chartFixedScale", 0),
            ("Network_widgetActivationThreshold", true), ("Network_updateICMPInterval", 9),
            ("CPU_usagePerCore", 1), ("RAM_usagePerCore", true), ("RAM_textWidgetValue", "\n"),
            ("RAM_state_widgetInk", "pressure"), ("Disk_pie_chart_widgetInk", "pressure"),
            ("GPU_line_chart_historyCount", 1024), ("CPU_line_chart_uploadColor", "green"),
            ("GPU_notifications_usage_value", 101), ("RAM_notifications_pressure_value", 4),
            ("Clock_list", Data("{}".utf8)), ("Sensors_hid", "true"), ("sensor_Tp09_popup", 1),
            ("GPU_gpu", "IOService:\n"), ("Disk_updateSMARTInterval", 31),
            ("Disk_textWidgetValue", String(repeating: "x", count: 257)),
            ("ble_", true), ("ble_a\nb", true), ("Battery_timeFormat", "milliseconds"),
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
        let duplicateShortcuts = try fixture(["CPU_popup_keyboardShortcut": [55, 8], "RAM_popup_keyboardShortcut": [55, 8]])
        #expect(throws: Error.self) { try SettingsArchive(duplicateShortcuts) }
        let conflictingBars = try fixture(["CPU_usagePerCore": true, "CPU_splitValue": true])
        #expect(throws: Error.self) { try SettingsArchive(conflictingBars) }
        let conflictingFrame = try fixture(["RAM_line_chart_box": true, "RAM_line_chart_frame": true])
        #expect(throws: Error.self) { try SettingsArchive(conflictingFrame) }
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
