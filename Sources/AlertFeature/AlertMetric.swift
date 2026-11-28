public enum AlertMetric: Hashable, Sendable {
    case cpuTotal, cpuSystem, cpuUser, efficiency, performance, superCores
    case ramUsed, ramFree
    case temperature(String), fan(String)

    public var label: String {
        switch self {
        case .cpuTotal: "Total load"
        case .cpuSystem: "System load"
        case .cpuUser: "User load"
        case .efficiency: "Efficiency cores load"
        case .performance: "Performance cores load"
        case .superCores: "Super cores load"
        case .ramUsed: "RAM utilization"
        case .ramFree: "Free RAM"
        case .temperature(let key), .fan(let key): key
        }
    }

    var key: String {
        switch self {
        case .cpuTotal: "CPU_notifications_totalLoad"
        case .cpuSystem: "CPU_notifications_systemLoad"
        case .cpuUser: "CPU_notifications_userLoad"
        case .efficiency: "CPU_notifications_eCoresLoad"
        case .performance: "CPU_notifications_pCoresLoad"
        case .superCores: "CPU_notifications_sCoresLoad"
        case .ramUsed: "RAM_notifications_total"
        case .ramFree: "RAM_notifications_free"
        case .temperature(let key), .fan(let key): "sensor_\(key)_notification"
        }
    }

    var title: String {
        switch self {
        case .ramUsed, .ramFree: "RAM utilization threshold"
        case .temperature, .fan: "Sensor threshold"
        default: "CPU usage threshold"
        }
    }

    public var allowedLevels: [Int] {
        switch self {
        case .temperature: [30,35,40,45,50,55,60,65,70,75,80,85,90,96,100,105,110]
        case .fan: [3] + Array(stride(from: 5, through: 95, by: 5)) + [97, 100]
        default: Array(1...100)
        }
    }

    var isTemperature: Bool {
        if case .temperature = self { true } else { false }
    }
}

public struct AlertSetting: Equatable, Sendable {
    public let enabled: Bool
    /// Degrees Celsius for temperature; whole percent for all other metrics.
    public let level: Int

    public init(enabled: Bool, level: Int) {
        self.enabled = enabled
        self.level = level
    }
}
