import AlertFeature
import CPUFeature
import Foundation
import MonitoringCore
import NetworkFeature
import SensorsFeature
import SettingsUI

struct BluetoothBatterySample: Equatable, Sendable {
    let id: String
    let name: String
    let fraction: Double?
}

@MainActor
final class AppAlerts {
    private let defaults: UserDefaults
    private let monitor: AlertMonitor
    private var localAddress: String?
    private var publicAddress: String?
    private let legacy: [Metric: AlertMetric] = [.cpu: .cpuTotal, .ram: .ramUsed]
    private var clusters: Set<CPUCluster> = []
    private var sensors: [AlertMetric: String] = [:]
    private var devices: [AlertMetric: String] = [:]
    private(set) var sensorKeys: Set<String> = []

    init(defaults: UserDefaults = .standard, delivery: any AlertDelivery = UserAlertDelivery()) {
        self.defaults = defaults
        monitor = AlertMonitor(defaults: defaults, delivery: delivery)
        loadSensorKeys()
    }

    var settings: [Metric: UtilizationAlert] {
        legacy.compactMapValues { key in
            let saved = monitor.setting(for: key)
            return UtilizationAlert(enabled: saved.enabled, percent: saved.level)
        }
    }

    private var keys: [Metric: [AlertMetric]] {
        var cpu: [AlertMetric] = [.cpuTotal, .cpuSystem, .cpuUser]
        if clusters.contains(.efficiency) { cpu.append(.efficiency) }
        if clusters.contains(.performance) { cpu.append(.performance) }
        if clusters.contains(.super) { cpu.append(.superCores) }
        return [.cpu: cpu, .ram: [.ramUsed, .ramFree, .ramPressure, .ramSwap], .gpu: [.gpuUsage],
                .disk: [.diskUsed], .battery: [.batteryLow, .batteryHigh],
                .network: [.networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi, .networkConnection],
                .sensors: sensors.keys.sorted { $0.label < $1.label }, .bluetooth: devices.keys.sorted { $0.label < $1.label }]
    }

    var notificationSettings: [Metric: [NotificationChoice]] {
        let net = NetworkPreferences(defaults)
        return keys.mapValues { list in list.map { key in
            let reason: String? = switch key {
            case .networkPublicIP where !net.publicIP: "Enable public IP lookup in Module settings."
            case .networkConnection where net.probeHost.isEmpty: "Set a connectivity host in Module settings."
            default: nil
            }
            return NotificationChoice(key, title: sensors[key] ?? devices[key], setting: monitor.setting(for: key), unavailableReason: reason)
        } }
    }

    func setSensorInventory(_ inventory: [SensorReading]) {
        sensors.removeAll(keepingCapacity: true)
        for reading in inventory {
            if reading.unit == .celsius { sensors[.temperature(reading.key)] = reading.name }
            if reading.unit == .rpm, reading.maximumRPM != nil { sensors[.fan(reading.key)] = reading.name }
        }
    }

    private func loadSensorKeys() {
        sensorKeys = Set(defaults.dictionaryRepresentation().keys.compactMap(AlertMetric.savedSensor)
            .filter { monitor.setting(for: $0).enabled }.map(\.label))
    }

    func reload() {
        monitor.reload()
        localAddress = nil
        publicAddress = nil
        loadSensorKeys()
    }

    func set(_ metric: Metric, percent: Int?) {
        guard let key = legacy[metric] else { return }
        set(key, setting: .init(enabled: percent != nil, level: percent ?? monitor.setting(for: key).level))
    }

    func set(_ key: AlertMetric, setting: AlertSetting) {
        let old = monitor.setting(for: key)
        guard monitor.configure(key, setting: setting) else { return }
        switch key {
        case .temperature(let id), .fan(let id):
            if setting.enabled { sensorKeys.insert(id) } else { sensorKeys.remove(id) }
        default: break
        }
        if setting.enabled && !old.enabled {
            Task {
                do { _ = try await UserAlertDelivery.requestPermission() }
                catch { NSLog("Better Stats notification permission: %@", error.localizedDescription) }
            }
        }
    }

    /// Returns true when the settings panel's available hardware choices have changed.
    @discardableResult
    func observe(_ reading: MetricReading) -> Bool {
        switch reading {
        case .cpu(let sample):
            monitor.observe(.cpuTotal, value: sample.totalUsage)
            monitor.observe(.cpuSystem, value: sample.systemLoad)
            monitor.observe(.cpuUser, value: sample.userLoad)
            monitor.observe(.efficiency, value: sample.clusterUsage[.efficiency])
            monitor.observe(.performance, value: sample.clusterUsage[.performance])
            monitor.observe(.superCores, value: sample.clusterUsage[.super])
            // Cluster topology is fixed for the lifetime of the app, even if a core has no ticks this interval.
            if clusters.isEmpty, !sample.clusterUsage.isEmpty {
                clusters = Set(sample.perCore.compactMap(\.cluster))
                return true
            }
        case .ram(let sample):
            monitor.observe(.ramUsed, value: sample.usage)
            monitor.observe(.ramFree, value: Double(sample.free) / Double(sample.total))
            monitor.observe(.ramPressure, value: sample.pressure.map { Double($0.rawValue) })
            monitor.observeSwap(usedBytes: sample.swap?.used)
        case .network(let sample):
            network(interface: sample.interfaceName)
        case .sensors(let sample):
            var missing = sensorKeys
            for reading in sample.readings where sensorKeys.contains(reading.key) {
                missing.remove(reading.key)
                switch reading.unit {
                case .celsius:
                    monitor.observe(.temperature(reading.key), value: reading.value, name: reading.name)
                case .rpm:
                    let ratio = reading.maximumRPM.flatMap { max in max > 0 ? reading.value.map { $0 / max } : nil }
                    monitor.observe(.fan(reading.key), value: ratio, name: reading.name)
                default: break
                }
            }
            for id in missing {
                monitor.observe(.temperature(id), value: nil)
                monitor.observe(.fan(id), value: nil)
            }
        case .module(let sample):
            switch sample.metric {
            case .gpu: monitor.observe(.gpuUsage, value: sample.fraction)
            case .disk: monitor.observe(.diskUsed, value: sample.fraction)
            case .battery:
                if sample.isBatteryPowered == true, sample.isCharging == false {
                    monitor.observe(.batteryLow, value: sample.fraction)
                } else if sample.isBatteryPowered == false || sample.isCharging == true { monitor.reset(.batteryLow) }
                else { monitor.observe(.batteryLow, value: nil) }
                if sample.isBatteryPowered == false, sample.isCharging == true { monitor.observe(.batteryHigh, value: sample.fraction) }
                else if sample.isCharging == false || sample.isBatteryPowered == true { monitor.reset(.batteryHigh) }
                else { monitor.observe(.batteryHigh, value: nil) }
            case .bluetooth:
                var current: [AlertMetric: String] = [:]
                for device in sample.bluetoothDevices {
                    let key = AlertMetric.bluetoothBattery(device.id)
                    guard device.fraction.map({ (0...1).contains($0) }) == true || devices[key] != nil else { continue }
                    current[key] = device.name
                    monitor.observe(key, value: device.fraction, name: device.name)
                }
                if current != devices {
                    for key in devices.keys where current[key] == nil { monitor.reset(key) }
                    devices = current
                    return true
                }
            default: break
            }
        case .unavailable(let metric, _):
            if metric == .network { network(interface: nil) }
            else { for key in observedKeys(metric) { monitor.observe(key, value: nil) } }
        }
        return false
    }

    private func network(interface: String?) {
        monitor.observeInterface(interface)
        monitor.observeLocalIP(localAddress)
        monitor.observePublicIP(publicAddress)
    }

    var needsNetworkConfiguration: Bool {
        monitor.setting(for: .networkLocalIP).enabled || monitor.setting(for: .networkWiFi).enabled
    }

    func observeNetworkConfiguration(_ snapshot: NetworkConfiguration?, wifi: WiFiDetails?) {
        localAddress = snapshot?.localIPv4.first?.debugDescription ?? snapshot?.localIPv6.first { !$0.isLinkLocal }?.debugDescription
        monitor.observeWiFi(wifi?.ssid)
    }

    func observePublicIP(_ address: NetworkConfiguration.Address?) {
        publicAddress = address?.description
    }

    func observeProbe(_ result: NetworkProbeResult) {
        switch result {
        case .reachable: monitor.observeConnectivity(true)
        case .unreachable: monitor.observeConnectivity(false)
        case .unavailable: monitor.observeConnectivity(nil)
        }
    }

    private func observedKeys(_ metric: Metric) -> [AlertMetric] {
        if metric == .sensors {
            return sensorKeys.flatMap { [AlertMetric.temperature($0), .fan($0)] }
        }
        return keys[metric] ?? []
    }

    func suspend(_ metric: Metric) {
        if metric == .network { localAddress = nil; publicAddress = nil }
        for key in observedKeys(metric) { monitor.reset(key) }
    }
}
