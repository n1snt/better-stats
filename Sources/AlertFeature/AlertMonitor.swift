import Foundation

@MainActor
public final class AlertMonitor {
    private let defaults: UserDefaults
    private let delivery: any AlertDelivery
    private var settings: [AlertMetric: AlertSetting] = [:]
    private var pending = Set<AlertMetric>()
    private var active = Set<AlertMetric>()
    private var baseline: [AlertMetric: String] = [:]
    private var changes: [AlertMetric: (value: String, count: Int)] = [:]

    public init(defaults: UserDefaults = .standard, delivery: any AlertDelivery = UserAlertDelivery()) {
        self.defaults = defaults
        self.delivery = delivery
    }

    public func setting(for metric: AlertMetric) -> AlertSetting {
        if let cached = settings[metric] { return cached }
        let setting = metric.load(from: defaults)
        settings[metric] = setting
        return setting
    }

    @discardableResult
    public func configure(_ metric: AlertMetric, setting: AlertSetting) -> Bool {
        guard (metric == .ramSwap) == (setting.swapUnit != nil),
              metric.allowedLevels.contains(setting.level), setting != self.setting(for: metric) else { return false }
        reset(metric)
        metric.save(setting, to: defaults)
        settings[metric] = setting
        return true
    }

    public func reload() {
        for metric in settings.keys { reset(metric) }
        settings.removeAll()
    }

    /// Fractions for utilization/batteries/fans, Celsius for sensors and raw pressure event levels for memory.
    public func observe(_ metric: AlertMetric, value: Double?, name: String? = nil) {
        let setting = setting(for: metric)
        guard setting.enabled else { return }
        guard let value, value.isFinite else { pending.remove(metric); return }
        let threshold: Double
        switch metric {
        case .ramSwap, .networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi, .networkConnection: return
        case .ramPressure:
            guard value == 1 || value == 2 || value == 4 else { pending.remove(metric); return }
            threshold = Double(setting.level)
        case .temperature:
            guard value > 0, value <= 120 else { pending.remove(metric); return }
            threshold = Double(setting.level)
        default:
            guard (0...1).contains(value) else { pending.remove(metric); return }
            threshold = Double(setting.level) / 100
        }
        let matches: Bool
        switch metric {
        case .ramFree, .batteryLow, .bluetoothBattery: matches = value <= threshold
        default: matches = value >= threshold
        }
        let level = Int(metric.isTemperature || metric == .ramPressure ? value : value * 100)
        crossing(metric, matches: matches, subtitle: "\(name ?? metric.label): \(metric.displayLevel(level))")
    }

    public func observeSwap(usedBytes: Int64?) {
        let setting = setting(for: .ramSwap)
        guard setting.enabled, let unit = setting.swapUnit else { return }
        guard let usedBytes, usedBytes >= 0 else { pending.remove(.ramSwap); return }
        crossing(.ramSwap, matches: usedBytes >= Int64(setting.level) * unit.bytes,
                 subtitle: "Swap size: \(ByteCountFormatter.string(fromByteCount: usedBytes, countStyle: .file))")
    }

    private func crossing(_ metric: AlertMetric, matches: Bool, subtitle: @autoclosure () -> String) {
        guard matches else { reset(metric); return }
        guard !active.contains(metric), !pending.insert(metric).inserted else { return }
        pending.remove(metric)
        active.insert(metric)
        delivery.show(id: metric.key, title: metric.title, subtitle: subtitle())
    }

    public func reset(_ metric: AlertMetric) {
        pending.remove(metric)
        baseline.removeValue(forKey: metric)
        changes.removeValue(forKey: metric)
        if active.remove(metric) != nil { delivery.clear(id: metric.key) }
    }

    private func change(_ metric: AlertMetric, value: String?, count: Int, title: String, subtitle: String?) {
        guard setting(for: metric).enabled else { return }
        guard let value, !value.isEmpty else { changes.removeValue(forKey: metric); return }
        guard let previous = baseline[metric] else { baseline[metric] = value; return }
        guard previous != value else { changes.removeValue(forKey: metric); return }
        let old = changes[metric]
        let seen = old?.value == value ? (old?.count ?? 0) + 1 : 1
        guard seen >= count else { changes[metric] = (value, seen); return }
        changes.removeValue(forKey: metric)
        baseline[metric] = value
        active.insert(metric)
        delivery.show(id: metric.key, title: title, subtitle: subtitle ?? value)
    }

    public var interfaceEnabled: Bool { setting(for: .networkInterface).enabled }
    public func setInterfaceEnabled(_ enabled: Bool) { configure(.networkInterface, setting: .init(enabled: enabled, level: 1)) }
    public func observeInterface(_ name: String?) {
        change(.networkInterface, value: name, count: 1, title: AlertMetric.networkInterface.label, subtitle: nil)
    }
    public func observeLocalIP(_ address: String?) {
        change(.networkLocalIP, value: address, count: 3, title: AlertMetric.networkLocalIP.label, subtitle: nil)
    }
    public func observePublicIP(_ address: String?) {
        change(.networkPublicIP, value: address, count: 3, title: AlertMetric.networkPublicIP.label, subtitle: nil)
    }
    public func observeWiFi(_ ssid: String?) {
        change(.networkWiFi, value: ssid, count: 1, title: AlertMetric.networkWiFi.label, subtitle: "")
    }
    public func observeConnectivity(_ reachable: Bool?) {
        let status = reachable.map { $0 ? "Reachable" : "Unreachable" }
        change(.networkConnection, value: status, count: setting(for: .networkConnection).level,
               title: "Connectivity changed", subtitle: status)
    }
}
