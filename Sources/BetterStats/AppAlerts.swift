import AlertFeature
import Foundation
import MonitoringCore
import SettingsUI

@MainActor
final class AppAlerts {
    private var monitor = AlertMonitor(defaults: .standard)
    private let supported: [Metric: AlertMetric] = [.cpu: .cpuTotal, .ram: .ramUsed]

    var settings: [Metric: UtilizationAlert] {
        supported.compactMapValues { key in
            let saved = monitor.setting(for: key)
            return UtilizationAlert(enabled: saved.enabled, percent: saved.level)
        }
    }

    func reload() {
        for key in supported.values { monitor.reset(key) }
        monitor = AlertMonitor(defaults: .standard)
    }

    func set(_ metric: Metric, percent: Int?) {
        guard let key = supported[metric] else { return }
        let old = monitor.setting(for: key)
        let level = percent ?? old.level
        guard (1...100).contains(level) else { return }
        monitor.configure(key, setting: .init(enabled: percent != nil, level: level))
        if percent != nil && !old.enabled {
            Task {
                do { _ = try await UserAlertDelivery.requestPermission() }
                catch { NSLog("Better Stats notification permission: %@", error.localizedDescription) }
            }
        }
    }

    func observe(_ reading: MetricReading) {
        switch reading {
        case .cpu(let sample): monitor.observe(.cpuTotal, value: sample.totalUsage)
        case .ram(let sample): monitor.observe(.ramUsed, value: sample.usage)
        case .unavailable(let metric, _):
            if let key = supported[metric] { monitor.observe(key, value: nil) }
        case .network, .sensors: break
        }
    }

    func suspend(_ metric: Metric) {
        if let key = supported[metric] { monitor.reset(key) }
    }
}
