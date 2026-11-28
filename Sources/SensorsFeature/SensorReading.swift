public enum SensorUnit: String, Sendable {
    case celsius = "°C", watts = "W", wattHours = "Wh", volts = "V", amperes = "A", rpm = "RPM"

    public var group: String {
        switch self {
        case .celsius: "Temperature"
        case .watts: "Power"
        case .wattHours: "Energy"
        case .volts: "Voltage"
        case .amperes: "Current"
        case .rpm: "Fans"
        }
    }
}

public struct SensorReading: Sendable {
    public let key: String
    public let name: String
    public let unit: SensorUnit
    /// nil when the key exists but this sample is unavailable or out of range.
    public let value: Double?
    public let maximumRPM: Double?
    /// A separately requested alert or selected-only key need not belong to the visible inventory.
    public internal(set) var inPopupInventory = true
}

public struct SensorsSample: Sendable {
    public let selected: SensorReading?
    public let readings: [SensorReading]
    public let stack: [SensorReading]

    public init(selected: SensorReading?, readings: [SensorReading], stack: [SensorReading] = []) {
        self.selected = selected
        self.readings = readings
        self.stack = stack
    }
}
