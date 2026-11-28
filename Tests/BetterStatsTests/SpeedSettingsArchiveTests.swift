import Foundation
import Testing
@testable import BetterStats

@MainActor
struct SpeedSettingsArchiveTests {
    // Stats d57b39db Kit/Widgets/Speed.swift; Better Stats' original reverseOrder stays importable.
    @Test func speedChoicesRoundTripWithoutCoercingTypes() throws {
        let settings: [String: Any] = [
            "Network_speed_displayValue": "io", "Network_speed_mode": "oneRow", "Network_speed_icon": "dots",
            "Network_speed_value": false, "Network_speed_valueColor": "constant", "Network_speed_iconColor": "transparent",
            "Disk_speed_iconAlignment": "right", "Disk_speed_valueAlignment": "center", "Disk_speed_monochrome": true,
            "Disk_speed_downloadColor": "orange", "Disk_speed_uploadColor": "accent", "Disk_speed_reverseOrder": true
        ]
        let archive = try SettingsArchive(SettingsArchive.export(settings))
        #expect(NSDictionary(dictionary: archive.replacingSettings(in: [:])).isEqual(to: settings))
        for (key, bad) in [("value", 0 as Any), ("monochrome", "true"), ("mode", true),
                           ("displayValue", "ii"), ("iconAlignment", "center"), ("iconColor", "none"),
                           ("uploadColor", "pressure"), ("valueAlignment", "bottom")] {
            #expect(throws: SettingsArchive.ArchiveError.self) { try SettingsArchive.export(["Network_speed_\(key)": bad]) }
        }
    }
}
