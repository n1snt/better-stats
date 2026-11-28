import Foundation
import SensorsFeature

/// A popup captures the display preferences when opened, not once per sensor row.
struct PopupUnits {
    let showThreads: Bool
    let fanPercent: Bool
    let temperature: UnitTemperature
    let bits: Bool
    let speedUnit: String?

    init(_ defaults: UserDefaults = .standard) {
        showThreads = defaults.bool(forKey: "CPU_hyperhreading") // Stats' stored spelling
        fanPercent = defaults.string(forKey: "Sensors_popup_fanValue") != "rpm"
        bits = defaults.string(forKey: "Network_base") == "bit"
        speedUnit = defaults.string(forKey: "Network_speedUnit")?.uppercased()
        switch defaults.string(forKey: "temperature_units") {
        case "fahrenheit": temperature = .fahrenheit
        case "celsius": temperature = .celsius
        default:
            let formatter = MeasurementFormatter()
            formatter.unitStyle = .short
            temperature = formatter.string(from: Measurement(value: 0, unit: UnitTemperature.celsius)).hasSuffix("F") ? .fahrenheit : .celsius
        }
    }

    func degrees(_ celsius: Double) -> Double {
        temperature == .fahrenheit ? celsius * 1.8 + 32 : celsius
    }

    func sensor(_ reading: SensorReading) -> String? {
        guard let value = reading.value, value.isFinite else { return nil }
        if reading.unit == .celsius {
            return degrees(value).formatted(.number.precision(.fractionLength(1))) + temperature.symbol
        }
        if reading.unit == .rpm {
            if fanPercent, let max = reading.maximumRPM, max.isFinite, max > 0 {
                return (value / max).formatted(.percent.precision(.fractionLength(0)))
            }
            return value.formatted(.number.precision(.fractionLength(0))) + " RPM"
        }
        let digits = value >= 100 ? 0 : (reading.unit == .volts ? 3 : 2)
        return value.formatted(.number.precision(.fractionLength(digits))) + " " + reading.unit.rawValue
    }

    func speed(_ bytesPerSecond: Double) -> String? {
        let value = bytesPerSecond * (bits ? 8 : 1)
        guard value.isFinite, value >= 0 else { return nil }
        let factors: [(String, Double)] = [("K", 1e3), ("M", 1e6), ("G", 1e9), ("T", 1e12)]
        let fixed = factors.first { $0.0 + "B" == speedUnit }
        let (prefix, factor) = fixed ?? factors.last { value >= $0.1 } ?? factors[0]
        let digits = fixed != nil ? 2 : (factor >= 1e9 || (factor == 1e6 && value < 1e8) ? 1 : 0)
        let number = fixed == nil && value < 1e3 ? 0 : value / factor
        return number.formatted(.number.precision(.fractionLength(digits))) + " " + prefix + (bits ? "b/s" : "B/s")
    }
}
