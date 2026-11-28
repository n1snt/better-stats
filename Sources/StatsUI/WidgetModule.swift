public enum WidgetModule: String, CaseIterable, Sendable {
    case cpu = "CPU", ram = "RAM", network = "Network", sensors = "Sensors"
    case gpu = "GPU", disk = "Disk", battery = "Battery", bluetooth = "Bluetooth", clock = "Clock"

    public var styles: [MenuBarStyle] {
        switch self {
        case .cpu: [.label, .mini, .lineChart, .barChart, .pieChart, .tachometer, .icon]
        case .gpu: [.label, .mini, .lineChart, .barChart, .tachometer, .text, .icon]
        case .ram: [.label, .mini, .lineChart, .barChart, .pieChart, .memory, .tachometer, .text, .state, .icon]
        case .network: [.label, .speed, .networkChart, .state, .text, .icon]
        case .sensors: [.label, .mini, .stack, .barChart, .icon]
        case .disk: [.label, .mini, .barChart, .pieChart, .memory, .speed, .networkChart, .text, .icon]
        case .battery: [.label, .mini, .barChart, .battery, .batteryDetails, .icon, .text]
        case .bluetooth, .clock: [.label, .stack, .icon]
        }
    }

    public var defaultStyle: MenuBarStyle {
        switch self {
        case .network: .speed
        case .battery: .battery
        case .bluetooth, .clock: .stack
        default: .mini
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu.fill"
        case .ram: "memorychip"
        case .network: "network"
        case .sensors: "fanblades.fill"
        case .gpu: "tv"
        case .disk: "opticaldiscdrive"
        case .battery: "battery.100"
        case .bluetooth: "point.3.filled.connected.trianglepath.dotted"
        case .clock: "clock.fill"
        }
    }
}

public enum MenuBarStyle: String, Sendable {
    case mini, speed, stack = "sensors", lineChart = "line_chart", label, icon
    case barChart = "bar_chart", pieChart = "pie_chart", tachometer, text, memory, state
    case networkChart = "network_chart", battery, batteryDetails = "battery_details"

    public var title: String {
        switch self {
        case .stack: "Stack"
        case .barChart: "Bar chart"
        case .pieChart: "Pie chart"
        case .lineChart: "Line chart"
        case .networkChart: "Activity chart"
        case .batteryDetails: "Battery details"
        default: rawValue.capitalized
        }
    }
}

public enum WidgetPressure: Int, Sendable { case normal = 1, warning = 2, critical = 4 }

public enum WidgetCPUCluster: String, CaseIterable, Sendable {
    case efficiency, performance, `super`

    public var colorKey: String {
        switch self {
        case .efficiency: "CPU_eCoresColor"
        case .performance: "CPU_pCoresColor"
        case .super: "CPU_sCoresColor"
        }
    }
}

public struct WidgetClusterUsage: Equatable, Sendable {
    public let cluster: WidgetCPUCluster
    public let usage: Double?
    public init(_ cluster: WidgetCPUCluster, _ usage: Double?) {
        self.cluster = cluster
        self.usage = usage.flatMap { (0...1).contains($0) ? $0 : nil }
    }
}

public enum WidgetMeasurement: Equatable, Sendable {
    /// CPU and RAM usage are fractions of total, not percentages.
    case cpu(usage: Double, system: Double? = nil, user: Double? = nil, cores: [Double?] = [],
             logicalCores: [Double?] = [], clusters: [WidgetClusterUsage] = [])
    case ram(usage: Double, pressure: WidgetPressure? = nil, free: String? = nil, used: String? = nil,
             segments: [Double] = [], textFields: RAMWidgetText? = nil)
    case network(uploadBytesPerSecond: Double, downloadBytesPerSecond: Double, text: String? = nil, connected: Bool? = nil,
                 uploadText: String? = nil, downloadText: String? = nil)
    case sensors(selected: String?, stack: [String], fanFractions: [Double?] = [])
    case battery(BatteryWidgetReading)
    case moduleValue(module: WidgetModule, text: String?, lines: [String], fraction: Double?, readRate: Double?, writeRate: Double?,
                     readText: String? = nil, writeText: String? = nil)

    var module: WidgetModule {
        switch self {
        case .cpu: .cpu
        case .ram: .ram
        case .network: .network
        case .sensors: .sensors
        case .battery: .battery
        case let .moduleValue(module, _, _, _, _, _, _, _): module
        }
    }
}
