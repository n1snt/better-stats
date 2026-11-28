public enum SensorUnit: String, Sendable {
    case celsius = "°C", watts = "W", wattHours = "Wh", volts = "V", amperes = "A", rpm = "RPM"
}

public struct SensorReading: Sendable {
    public let key: String
    public let name: String
    public let unit: SensorUnit
    /// nil when the key exists but this sample is unavailable or out of range.
    public let value: Double?
    public let maximumRPM: Double?
}

public struct SensorsSample: Sendable {
    public let selected: SensorReading?
    public let readings: [SensorReading]
}
