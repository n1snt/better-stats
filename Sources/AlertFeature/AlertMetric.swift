public enum AlertMetric: Hashable, Sendable {
    case cpuTotal, cpuSystem, cpuUser, efficiency, performance, superCores
    case ramUsed, ramFree, ramPressure, ramSwap, gpuUsage, diskUsed, batteryLow, batteryHigh
    case networkInterface, networkLocalIP, networkPublicIP, networkWiFi, networkConnection
    case bluetoothBattery(String)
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
        case .ramPressure: "Memory pressure"
        case .ramSwap: "Swap size"
        case .gpuUsage: "GPU usage"
        case .diskUsed: "Disk utilization"
        case .batteryLow: "Low battery"
        case .batteryHigh: "High battery"
        case .networkInterface: "Network interface changed"
        case .networkLocalIP: "Local IP changed"
        case .networkPublicIP: "Public IP changed"
        case .networkWiFi: "Wi-Fi network changed"
        case .networkConnection: "Connectivity changed"
        case .bluetoothBattery(let id): id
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
        case .ramPressure: "RAM_notifications_pressure"
        case .ramSwap: "RAM_notifications_swap"
        case .gpuUsage: "GPU_notifications_usage"
        case .diskUsed: "Disk_notifications_utilization"
        case .batteryLow: "Battery_notifications_low"
        case .batteryHigh: "Battery_notifications_high"
        case .networkInterface: "Network_notifications_interface"
        case .networkLocalIP: "Network_notifications_localIP"
        case .networkPublicIP: "Network_notifications_publicIP"
        case .networkWiFi: "Network_notifications_wifi"
        case .networkConnection: "Network_notifications_connection"
        case .bluetoothBattery(let id): "ble_\(id)_notification"
        case .temperature(let key), .fan(let key): "sensor_\(key)_notification"
        }
    }

    var title: String {
        switch self {
        case .ramUsed, .ramFree, .ramPressure, .ramSwap: "RAM utilization threshold"
        case .gpuUsage: "GPU usage threshold"
        case .diskUsed: "Disk utilization threshold"
        case .bluetoothBattery: "Bluetooth battery threshold"
        case .batteryLow, .batteryHigh, .networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi, .networkConnection: label
        case .temperature, .fan: "Sensor threshold"
        default: "CPU usage threshold"
        }
    }

    public var allowedLevels: [Int] {
        switch self {
        case .temperature: [30,35,40,45,50,55,60,65,70,75,80,85,90,96,100,105,110]
        case .fan, .batteryLow, .batteryHigh, .bluetoothBattery: [3] + Array(stride(from: 5, through: 95, by: 5)) + [97, 100]
        case .ramPressure: [2, 4]
        case .ramSwap: Array(SwapSizeUnit.levels)
        case .networkConnection: Array(1...10)
        case .networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi: [1]
        default: Array(1...100)
        }
    }

    var isTemperature: Bool {
        if case .temperature = self { true } else { false }
    }

    var defaultLevel: Int {
        switch self {
        case .ramPressure, .networkConnection: 2
        case .ramSwap, .networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi: 1
        case .diskUsed, .batteryHigh: 80
        case .batteryLow, .bluetoothBattery: 20
        default: 75
        }
    }

    public func displayLevel(_ level: Int) -> String {
        switch self {
        case .temperature: "\(level) °C"
        case .ramPressure: level == 4 ? "Critical" : "Warning"
        case .ramSwap: "\(level)"
        case .networkConnection: level == 1 ? "1 sample" : "\(level) samples"
        default: "\(level)%"
        }
    }
}

public struct AlertSetting: Equatable, Sendable {
    public let enabled: Bool
    /// Size in swapUnit, Celsius, pressure event level, consecutive samples, or whole percent.
    public let level: Int
    public let swapUnit: SwapSizeUnit?

    public init(enabled: Bool, level: Int, swapUnit: SwapSizeUnit? = nil) {
        self.enabled = enabled
        self.level = level
        self.swapUnit = swapUnit
    }
}

public enum SwapSizeUnit: String, CaseIterable, Sendable {
    case byte, KB, MB, GB, TB

    public static let levels = 1...1024
    public var title: String { self == .byte ? "Bytes" : rawValue }
    var bytes: Int64 {
        switch self {
        case .byte: 1
        case .KB: 1_000
        case .MB: 1_000_000
        case .GB: 1_000_000_000
        case .TB: 1_000_000_000_000
        }
    }
}
