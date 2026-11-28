import Foundation
import MonitoringCore
import Testing
@testable import BetterStats

@MainActor
struct SensorStackOrderTests {
    // Stats Kit/Widgets/Stack.swift orders by per-entry index, not by sensor category.
    // Old Better Stats stacks sorted keys; imported partial orders keep that tie-break.
    @Test func orderSurvivesMissingDevicesSelectionChangesAndBackup() throws {
        let name = "SensorStackOrder.\(UUID())", key = SensorModulePreferences.stackOrderKey
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let offline = "NAND CH0 temp"
        for id in ["Tp09", offline, "F0Ac"] { SensorModulePreferences.setStackEnabled(true, id: id, defaults: defaults) }
        #expect(SensorModulePreferences(defaults).stack == ["F0Ac", offline, "Tp09"])
        defaults.set(["Tp09"], forKey: key)
        #expect(SensorModulePreferences(defaults).stack == ["Tp09", "F0Ac", offline])
        #expect(!SensorModulePreferences.moveStackSensor("Tp09", by: -1, defaults: defaults))
        #expect(SensorModulePreferences.moveStackSensor(offline, by: -1, defaults: defaults))
        let restored = try SettingsArchive(SettingsArchive.export(defaults.persistentDomain(forName: name) ?? [:]))
        defaults.setPersistentDomain(restored.replacingSettings(in: [:]), forName: name)
        #expect(SensorModulePreferences(defaults).stack == ["Tp09", offline, "F0Ac"])
        SensorModulePreferences.setStackEnabled(false, id: "Tp09", defaults: defaults)
        #expect(defaults.stringArray(forKey: key) == [offline, "F0Ac"])
        SensorModulePreferences.setStackEnabled(true, id: "IBAC", defaults: defaults)
        #expect(SensorModulePreferences(defaults).stack == [offline, "F0Ac", "IBAC"])
    }

    @Test func backupRejectsRepeatedInvalidOrUnselectedOrderEntries() throws {
        let key = SensorModulePreferences.stackOrderKey
        for order: Any in [["F0Ac", "F0Ac"], ["F0Ac", "Tp09"], ["F0Ac", ""], ["F0Ac\n"],
                           ["F0Ac_popup"], [String(repeating: "T", count: 129)], [1], "F0Ac"] as [Any] {
            let domain: [String: Any] = [key: order, "sensor_F0Ac": true, "sensor_Tp09": false]
            let plist = try PropertyListSerialization.data(fromPropertyList: [
                "format": "BetterStats.settings", "version": 1, "settings": domain
            ], format: .binary, options: 0)
            #expect(throws: SettingsArchive.ArchiveError.self) { try SettingsArchive(plist) }
        }
    }
}
