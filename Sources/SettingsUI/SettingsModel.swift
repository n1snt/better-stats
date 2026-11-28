import AlertFeature
import MonitoringCore
import StatsUI

public struct SensorChoice: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let group: String

    public init(id: String, name: String, group: String = "") {
        self.id = id
        self.name = name
        self.group = group
    }
}

public struct SettingsModel: Equatable, Sendable {
    public let enabled: Set<Metric>
    public let intervals: [Metric: SampleInterval]
    public let paused: Bool
    public let sensors: [SensorChoice]
    public let selectedSensorID: String?
    /// Include supported CPU/RAM alerts even when off, so their saved level is retained.
    public let alerts: [Metric: UtilizationAlert]
    public let styles: [Metric: MenuBarStyle]
    public let activeStyles: [Metric: [MenuBarStyle]]
    public let notifications: [Metric: [NotificationChoice]]
    /// Include only modules that can actually supply top processes.
    public let processLimits: [Metric: Int]
    public let combinedRAMProcesses: Bool
    public let networkInterfaces: [String]
    public let selectedInterface: String?
    public let processIntervals: [Metric: SampleInterval]
    public let colors: [Metric: WidgetColor]
    public let general: GeneralSettingsModel

    public init(enabled: Set<Metric>, intervals: [Metric: SampleInterval], paused: Bool,
                sensors: [SensorChoice] = [], selectedSensorID: String? = nil,
                alerts: [Metric: UtilizationAlert] = [:], styles: [Metric: MenuBarStyle] = [:],
                processLimits: [Metric: Int] = [:], combinedRAMProcesses: Bool = false,
                networkInterfaces: [String] = [], selectedInterface: String? = nil,
                processIntervals: [Metric: SampleInterval] = [:], colors: [Metric: WidgetColor] = [:],
                general: GeneralSettingsModel = .init(), activeStyles: [Metric: [MenuBarStyle]] = [:],
                notifications: [Metric: [NotificationChoice]] = [:]) {
        self.enabled = enabled
        self.intervals = intervals
        self.paused = paused
        self.sensors = sensors
        self.selectedSensorID = selectedSensorID
        self.alerts = alerts
        self.styles = styles
        self.activeStyles = activeStyles
        self.notifications = notifications
        self.processLimits = processLimits
        self.combinedRAMProcesses = combinedRAMProcesses
        self.networkInterfaces = networkInterfaces
        self.selectedInterface = selectedInterface
        self.processIntervals = processIntervals
        self.colors = colors
        self.general = general
    }
}

public enum SettingsAction: Equatable, Sendable {
    case general(GeneralSettingsAction)
    case setEnabled(Metric, Bool)
    case setInterval(Metric, SampleInterval)
    case setPaused(Bool)
    case selectSensor(String)
    /// Whole percent (1...100); nil turns off the alert without changing its saved level.
    case setAlertThreshold(Metric, percent: Int?)
    case setNotification(AlertMetric, AlertSetting)
    case setStyle(Metric, MenuBarStyle)
    case setActiveStyles(Metric, [MenuBarStyle])
    case setColor(Metric, WidgetColor)
    case setProcessLimit(Metric, Int)
    case setCombinedRAMProcesses(Bool)
    case selectInterface(String?)
    case resetNetworkTotals
    case setProcessInterval(Metric, SampleInterval)
}

public struct UtilizationAlert: Equatable, Sendable {
    public let enabled: Bool
    public let percent: Int

    public init?(enabled: Bool, percent: Int) {
        guard (1...100).contains(percent) else { return nil }
        self.enabled = enabled
        self.percent = percent
    }

    public var activePercent: Int? { enabled ? percent : nil }
}
