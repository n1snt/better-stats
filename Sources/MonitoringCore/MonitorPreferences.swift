import Foundation

@MainActor
public final class MonitorPreferences {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func isEnabled(_ metric: Metric) -> Bool {
        let key = "\(metric.rawValue)_state"
        return (defaults.object(forKey: key) as? Bool) ?? metric.enabledByDefault
    }

    public func setEnabled(_ enabled: Bool, for metric: Metric) {
        defaults.set(enabled, forKey: "\(metric.rawValue)_state")
    }

    public func interval(for metric: Metric) -> SampleInterval {
        if let interval = SampleInterval(rawValue: defaults.integer(forKey: "\(metric.rawValue)_updateInterval")) {
            return interval
        }
        switch metric {
        case .disk: return .ten
        case .battery, .bluetooth: return .fifteen
        default: return .standard
        }
    }

    public func setInterval(_ value: SampleInterval, for metric: Metric) {
        defaults.set(value.rawValue, forKey: "\(metric.rawValue)_updateInterval")
    }

    public var paused: Bool {
        get { defaults.bool(forKey: "pause") }
        set { defaults.set(newValue, forKey: "pause") }
    }

    public var combinedModules: Bool {
        get { defaults.object(forKey: "combinedModules") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "combinedModules") }
    }

    public var selectedSensor: String {
        get { defaults.string(forKey: "Sensors_sensor") ?? "Average System Total" }
        set { defaults.set(newValue, forKey: "Sensors_sensor") }
    }

    public func processLimit(for metric: Metric) -> Int {
        guard let limit = defaults.object(forKey: "\(metric.rawValue)_processes") as? Int,
              [0, 3, 5, 8, 10, 15].contains(limit) else { return 8 }
        return limit
    }

    public func setProcessLimit(_ value: Int, for metric: Metric) {
        guard [0, 3, 5, 8, 10, 15].contains(value) else { return }
        defaults.set(value, forKey: "\(metric.rawValue)_processes")
    }

    public var combinedRAMProcesses: Bool {
        get { defaults.bool(forKey: "RAM_combinedProcesses") }
        set { defaults.set(newValue, forKey: "RAM_combinedProcesses") }
    }

    public var selectedInterface: String? {
        get { defaults.string(forKey: "Network_interface") }
        set { defaults.set(newValue, forKey: "Network_interface") }
    }

    public func processInterval(for metric: Metric) -> SampleInterval {
        SampleInterval(rawValue: defaults.integer(forKey: "\(metric.rawValue)_updateTopInterval")) ?? .standard
    }

    public func setProcessInterval(_ interval: SampleInterval, for metric: Metric) {
        defaults.set(interval.rawValue, forKey: "\(metric.rawValue)_updateTopInterval")
    }
}
