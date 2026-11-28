public enum WidgetModule: String, CaseIterable, Sendable {
    case cpu = "CPU", ram = "RAM", network = "Network", sensors = "Sensors"

    public var styles: [MenuBarStyle] {
        switch self {
        case .cpu, .ram: [.mini, .lineChart, .label, .icon]
        case .network: [.speed, .label, .icon]
        // The reference marks Mini and Stack as defaults; only one is shown.
        case .sensors: [.mini, .stack, .label, .icon]
        }
    }

    public var defaultStyle: MenuBarStyle { styles[0] }

    var symbol: String {
        switch self {
        case .cpu: "cpu.fill"
        case .ram: "memorychip"
        case .network: "network"
        case .sensors: "fanblades.fill"
        }
    }
}

public enum MenuBarStyle: String, Sendable {
    case mini, speed, stack = "sensors", lineChart = "line_chart", label, icon
}

public enum WidgetPressure: Sendable { case normal, warning, critical }

public enum WidgetMeasurement: Equatable, Sendable {
    /// CPU and RAM usage are fractions of total, not percentages.
    case cpu(usage: Double), ram(usage: Double, pressure: WidgetPressure? = nil)
    case network(uploadBytesPerSecond: Double, downloadBytesPerSecond: Double)
    case sensors(selected: String?, stack: [String])

    var module: WidgetModule {
        switch self {
        case .cpu: .cpu
        case .ram: .ram
        case .network: .network
        case .sensors: .sensors
        }
    }
}
