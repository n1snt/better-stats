import Foundation
import MonitoringCore
import Testing
@testable import BetterStats
@testable import SensorsFeature

// Reference: Modules/Sensors/{values,main}.swift -- a stack uses independently enabled
// sensors; values below 9.95 retain one decimal, and fan bars use fractions of maximum RPM.
@Test func sensorStackAndBarsUseOnlyEnabledSensors() {
    let fan = SensorReading(key: "F0Ac", name: "Fan", unit: .rpm, value: 1800, maximumRPM: 6000)
    let missing = SensorReading(key: "F1Ac", name: "Fan 2", unit: .rpm, value: 400, maximumRPM: nil)
    let amps = SensorReading(key: "IBAC", name: "Battery", unit: .amperes, value: 1.23, maximumRPM: nil)
    let sample = SensorsSample(selected: amps, readings: [amps, fan, missing], stack: [fan, missing, amps])
    let measurement = sensorWidgetMeasurement(sample, temperature: .celsius, fanPercentage: true)
    #expect(measurement == .sensors(selected: "1A", stack: ["30%", "—", "1.2A"], fanFractions: [0.3, nil]))
    let rpm = sensorWidgetMeasurement(sample, temperature: .celsius, fanPercentage: false)
    #expect(rpm == .sensors(selected: "1A", stack: ["1800", "400", "1.2A"], fanFractions: [0.3, nil]))
}

@Test func sensorPopupSkipsHiddenRowsAndKeepsIndependentChartGaps() throws {
    let name = "SensorPopup.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    defaults.setPersistentDomain(["sensor_Test_chart": true, "sensor_F0Ac_popup": false, "temperature_units": "fahrenheit"], forName: name)
    let options = SensorModulePreferences(defaults), units = PopupUnits(defaults)
    let temperature = SensorReading(key: "Test", name: "Temperature A", unit: .celsius, value: 20, maximumRPM: nil)
    let fan = SensorReading(key: "F0Ac", name: "Fan", unit: .rpm, value: 0, maximumRPM: nil)
    let sample = SensorsSample(selected: nil, readings: [temperature, fan])
    var charts = SensorPopupCharts()
    charts.record(sample, preferences: options, capacity: 3)
    charts.gap()
    charts.record(nil, preferences: options, capacity: 3)
    let sections = charts.sections(sample, history: .init(capacity: 3), units: units, preferences: options, showGroups: true)
    #expect(!sections.contains { $0.title == "Fans" })
    let chart = try #require(sections.first { $0.title == "Temperature A history" }?.chart)
    #expect(chart.samples == [68, nil, nil] && chart.unit == " °F")
}
