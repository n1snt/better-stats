import Foundation
import SensorsFeature
import StatsUI

func sensorWidgetMeasurement(_ sample: SensorsSample, temperature: UnitTemperature, fanPercentage: Bool) -> WidgetMeasurement {
    func fanFraction(_ reading: SensorReading) -> Double? {
        guard let rpm = reading.value, let max = reading.maximumRPM, max.isFinite, max > 0,
              (0...max).contains(rpm) else { return nil }
        return rpm / max
    }
    func text(_ reading: SensorReading, stack: Bool) -> String? {
        guard var value = reading.value, value.isFinite else { return nil }
        var suffix = reading.unit.rawValue
        switch reading.unit {
        case .celsius:
            value = Measurement(value: value, unit: UnitTemperature.celsius).converted(to: temperature).value
            suffix = "°"
        case .rpm:
            if fanPercentage {
                guard let fraction = fanFraction(reading) else { return nil }
                value = fraction * 100
                suffix = "%"
            } else if stack { suffix = "" }
        default:
            if stack, value < 9.95 { return String(format: "%.1f", value) + suffix }
        }
        return Int(exactly: value.rounded()).map { "\($0)\(suffix)" }
    }
    let selected = sample.selected.flatMap { text($0, stack: false) }
    return .sensors(selected: selected,
                    stack: sample.stack.isEmpty ? (selected.map { [$0] } ?? []) : sample.stack.map { text($0, stack: true) ?? "—" },
                    fanFractions: sample.stack.filter { $0.unit == .rpm && $0.key != "Fastest fan" }.map(fanFraction))
}
