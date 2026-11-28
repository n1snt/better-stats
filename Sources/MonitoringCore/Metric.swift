public enum Metric: String, CaseIterable, Sendable {
    case cpu = "CPU"
    case ram = "RAM"
    case network = "Network"
    case sensors = "Sensors"

    public var enabledByDefault: Bool { self != .sensors }
}

public enum SampleInterval: Int, CaseIterable, Sendable {
    case one = 1, two = 2, three = 3, five = 5
    case ten = 10, fifteen = 15, thirty = 30, sixty = 60
}
