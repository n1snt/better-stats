import Foundation
import Testing
import MonitoringCore

@Test func sensorStatusKeysDoNotCaptureAlertsOrMalformedValues() throws {
    let name = "SensorOptions.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.setPersistentDomain(["sensor_F0Ac": true, "sensor_Tp09": true, "sensor_PSTR_popup": false,
                                  "sensor_Tp09_chart": true, "sensor_Tp09_notification": "40",
                                  "sensor_Tp00": 1, "sensor_\n": true], forName: name)
    var options = SensorModulePreferences(defaults)
    #expect(options.stack == ["F0Ac", "Tp09"])
    #expect(options.hidden == ["PSTR"])
    #expect(options.charts == ["Tp09"])
    options.limitStackReads(stackVisible: false, fanBarVisible: true)
    #expect(options.stack == ["F0Ac"])
    options.limitStackReads(stackVisible: false, fanBarVisible: false)
    #expect(options.stack.isEmpty)
}
