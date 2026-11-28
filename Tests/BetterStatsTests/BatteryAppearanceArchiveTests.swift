import Foundation
import Testing
@testable import BetterStats

@MainActor
struct BatteryAppearanceArchiveTests {
    @Test func referenceBatterySettingsAndLegacyOptionsRoundTrip() throws {
        let domain: [String: Any] = [
            "Battery_battery_additional": "innerPercentage", "Battery_battery_details_mode": "timeAndPercentage",
            "Battery_timeFormat": "long", "Battery_battery_hideAdditionalWhenFull": false, "Battery_battery_color": true,
            "Battery_battery_xlSize": true, "Battery_battery_chargerInside": false, "Battery_battery_showPercentage": true,
            "Battery_battery_details_showDetails": false
        ]
        let archive = try SettingsArchive(SettingsArchive.export(domain))
        #expect(NSDictionary(dictionary: archive.replacingSettings(in: [:])).isEqual(to: domain))
        for (key, value) in [("Battery_battery_xlSize", 1 as Any), ("Battery_battery_details_mode", "innerPercentage"),
                             ("Battery_battery_additional", "unknown"), ("Battery_battery_chargerInside", "false")] {
            #expect(throws: SettingsArchive.ArchiveError.self) { try SettingsArchive.export([key: value]) }
        }
    }
}
