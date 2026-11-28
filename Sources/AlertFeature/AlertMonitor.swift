import Foundation

@MainActor
public final class AlertMonitor {
    private let defaults: UserDefaults
    private let delivery: any AlertDelivery
    private var settings: [AlertMetric: AlertSetting] = [:]
    private var pending = Set<AlertMetric>()
    private var active = Set<AlertMetric>()
    private var lastInterface: String?
    private static let interfaceKey = "Network_notifications_interface_state"
    public private(set) var interfaceEnabled: Bool

    public init(defaults: UserDefaults = .standard, delivery: any AlertDelivery = UserAlertDelivery()) {
        self.defaults = defaults
        self.delivery = delivery
        self.interfaceEnabled = defaults.bool(forKey: Self.interfaceKey)
    }

    public func setting(for metric: AlertMetric) -> AlertSetting {
        if let cached = settings[metric] { return cached }
        let setting: AlertSetting
        switch metric {
        case .temperature, .fan:
            let stored = defaults.string(forKey: metric.key)
            let level = metric.allowedLevels.first { level in
                guard let stored, let value = Double(stored) else { return false }
                return value == (metric.isTemperature ? Double(level) : Double(level) / 100)
            }
            setting = .init(enabled: level != nil, level: level ?? 75)
        default:
            let stored = defaults.object(forKey: metric.key + "_value")
            let stateKey = metric.key + "_state"
            let legacyKey = metric == .ramUsed ? "RAM_notifications_totalUsage" : metric.key
            if stored == nil, defaults.object(forKey: stateKey) == nil,
               let text = defaults.string(forKey: legacyKey), let fraction = Double(text), (0.01...1).contains(fraction) {
                setting = .init(enabled: true, level: Int(fraction * 100))
                break
            }
            let level = stored == nil ? 75 : (stored as? Int ?? -1)
            let valid = metric.allowedLevels.contains(level)
            setting = .init(enabled: valid && defaults.bool(forKey: stateKey), level: valid ? level : 75)
        }
        settings[metric] = setting
        return setting
    }

    public func configure(_ metric: AlertMetric, setting: AlertSetting) {
        guard metric.allowedLevels.contains(setting.level), setting != self.setting(for: metric) else { return }
        reset(metric)
        settings[metric] = setting
        switch metric {
        case .temperature, .fan:
            let value = metric.isTemperature ? String(setting.level) : String(Double(setting.level) / 100)
            defaults.set(setting.enabled ? value : "", forKey: metric.key)
        default:
            defaults.set(setting.level, forKey: metric.key + "_value")
            defaults.set(setting.enabled, forKey: metric.key + "_state")
        }
    }

    /// Pass a fraction (0...1) for load/free/fan, Celsius for temperature, or nil for a failed read.
    public func observe(_ metric: AlertMetric, value: Double?, name: String? = nil) {
        let setting = setting(for: metric)
        guard setting.enabled else { return }
        guard let value, value.isFinite,
              metric.isTemperature ? value > 0 && value <= 120 : (0...1).contains(value) else {
            pending.remove(metric)
            return
        }
        let threshold = metric.isTemperature ? Double(setting.level) : Double(setting.level) / 100
        guard metric == .ramFree ? value <= threshold : value >= threshold else {
            reset(metric)
            return
        }
        guard !active.contains(metric) else { return }
        if pending.insert(metric).inserted { return }
        pending.remove(metric)
        active.insert(metric)
        let text = metric.isTemperature ? "\(Int(value)) °C" : "\(Int(value * 100))%"
        delivery.show(id: metric.key, title: metric.title, subtitle: "\(name ?? metric.label): \(text)")
    }

    public func reset(_ metric: AlertMetric) {
        pending.remove(metric)
        if active.remove(metric) != nil { delivery.clear(id: metric.key) }
    }

    public func setInterfaceEnabled(_ enabled: Bool) {
        guard enabled != interfaceEnabled else { return }
        interfaceEnabled = enabled
        defaults.set(enabled, forKey: Self.interfaceKey)
        lastInterface = nil
        if !enabled { delivery.clear(id: Self.interfaceKey) }
    }

    public func observeInterface(_ name: String?) {
        guard interfaceEnabled, let name, !name.isEmpty else { return }
        defer { lastInterface = name }
        guard let lastInterface, lastInterface != name else { return }
        delivery.show(id: Self.interfaceKey, title: "Network interface changed", subtitle: name)
    }
}
