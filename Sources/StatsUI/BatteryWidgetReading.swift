import Foundation

public struct BatteryWidgetReading: Equatable, Sendable {
    public enum Power: Equatable, Sendable {
        case battery, charging, pluggedIn, adapterUnknown, unknown
    }
    let level: Double?
    let minutes: Int?
    let held: Bool?
    let power: Power
    let text: String?

    public init(level: Double?, minutes: Int? = nil, onBattery: Bool? = nil, charging: Bool? = nil,
                held: Bool? = nil, text: String? = nil) {
        self.level = level.flatMap { (0...1).contains($0) ? $0 : nil }
        self.minutes = minutes.flatMap { (1...Int(Int32.max)).contains($0) ? $0 : nil }
        self.held = held
        self.text = text
        power = switch (onBattery, charging) {
        case (false, true): .charging
        case (false, false): .pluggedIn
        case (false, nil): .adapterUnknown
        case (true, false), (true, nil): .battery
        default: .unknown
        }
    }

    public static func time(_ minutes: Int?, short: Bool) -> String? {
        guard let minutes, (1...Int(Int32.max)).contains(minutes) else { return nil }
        let hours = minutes / 60, minute = minutes % 60
        let padded = minute < 10 ? "0\(minute)" : String(minute)
        if short { return "\(hours):\(padded)" }
        if hours == 0 { return "\(padded)min" }
        return minute == 0 ? "\(hours)h" : "\(hours)h \(padded)min"
    }
}
