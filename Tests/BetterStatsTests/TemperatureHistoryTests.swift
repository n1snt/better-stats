import Foundation
import Testing
@testable import BetterStats
@testable import SensorsFeature

@Test func switchingUnitsConvertsSensorHistoryIncludingPreviouslyRecordedReadings() throws {
    let domain = "TemperatureHistoryTests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let sensor = SensorReading(key: "test", name: "Temperature", unit: .celsius, value: 20, maximumRPM: nil)
    let sample = SensorsSample(selected: sensor, readings: [sensor])
    var history = PopupHistory(capacity: 3)
    history.record(.sensors(sample))
    history.gap()
    for (unit, symbol, expected) in [("celsius", "°C", 20.0), ("fahrenheit", "°F", 68.0)] {
        defaults.set(unit, forKey: "temperature_units")
        let chart = try #require(sensorSections(sample, history: history, units: PopupUnits(defaults)).first?.chart)
        #expect(chart.samples == [expected, nil])
        #expect(chart.unit == " " + symbol)
    }
}
