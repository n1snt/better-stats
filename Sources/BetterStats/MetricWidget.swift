import AppKit
import MonitoringCore
import SensorsFeature
import StatsUI

extension Metric {
    var widgetModule: WidgetModule {
        switch self {
        case .cpu: .cpu
        case .gpu: .gpu
        case .ram: .ram
        case .disk: .disk
        case .network: .network
        case .sensors: .sensors
        case .battery: .battery
        case .bluetooth: .bluetooth
        case .clock: .clock
        }
    }
}

@MainActor
final class MetricWidget {
    let view: MenuBarWidget
    var width: CGFloat { view.intrinsicContentSize.width }
    private var sensorSample: SensorsSample?
    var fanPercentage = true
    var networkOptions = NetworkPreferences()
    var diskRateFormat = DiskRateFormat()
    var networkConnected: Bool?
    var temperature: UnitTemperature = .celsius {
        didSet {
            if temperature != oldValue, let sensorSample {
                _ = present(sensorWidgetMeasurement(sensorSample, temperature: temperature, fanPercentage: fanPercentage))
            }
        }
    }

    init(_ metric: Metric, style: MenuBarStyle?) {
        view = MenuBarWidget(module: metric.widgetModule, style: style)
    }

    @discardableResult
    func update(_ reading: MetricReading) -> Bool {
        let measurement: WidgetMeasurement?
        switch reading {
        case let .cpu(value):
            let bar = view.style == .barChart
            let cores = bar ? value.coreUsage(showHyperthreads: false) : []
            let logical = bar && cores.count != value.perCore.count ? value.coreUsage(showHyperthreads: true) : []
            let groups: [WidgetClusterUsage] = bar ? WidgetCPUCluster.allCases.compactMap { kind in
                guard let match = value.perCore.first(where: { $0.cluster?.rawValue == kind.rawValue })?.cluster else { return nil }
                return WidgetClusterUsage(kind, value.clusterUsage[match])
            } : []
            measurement = .cpu(usage: value.totalUsage, system: value.systemLoad, user: value.userLoad, cores: cores,
                               logicalCores: logical, clusters: groups)
        case let .ram(value):
            let pressure: WidgetPressure? = switch value.pressure {
            case .normal: .normal
            case .warning: .warning
            case .critical: .critical
            case nil: nil
            }
            let needsBytes = view.style == .memory
            let segments = view.style == .pieChart || view.style == .barChart || view.style == .tachometer
                ? [value.app, value.wired, value.compressed].map { Double($0) / Double(value.total) } : []
            var textFields: RAMWidgetText?
            if view.style == .text {
                var sizes: [RAMWidgetText.Size: Int64] = [
                    .used: value.used, .free: value.free, .total: value.total, .active: value.active, .inactive: value.inactive,
                    .compressed: value.compressed, .wired: value.wired, .app: value.app, .cache: value.cache,
                ]
                if let swap = value.swap {
                    sizes[.swapUsed] = swap.used
                    sizes[.swapFree] = swap.free
                    sizes[.swapTotal] = swap.total
                }
                textFields = RAMWidgetText(sizes: sizes, swapins: value.swapins, swapouts: value.swapouts,
                                           pressure: pressure, percentage: value.pressurePercentage)
            }
            measurement = .ram(usage: value.usage, pressure: pressure,
                               free: needsBytes ? RAMWidgetText.bytes(value.free) : nil,
                               used: needsBytes ? RAMWidgetText.bytes(value.used) : nil,
                               segments: segments, textFields: textFields)
        case let .network(value):
            let rates = networkOptions.widgetRates(upload: value.sentBytesPerSecond, download: value.receivedBytesPerSecond)
            let needsText = view.style == .speed || view.style == .text
            let down = needsText ? networkOptions.speed(rates.download) : nil
            measurement = .network(uploadBytesPerSecond: rates.upload, downloadBytesPerSecond: rates.download,
                                   text: view.style == .text ? value.widgetText : nil, connected: networkConnected,
                                   uploadText: needsText ? networkOptions.speed(rates.upload) : nil, downloadText: down)
        case let .sensors(value):
            sensorSample = value
            measurement = sensorWidgetMeasurement(value, temperature: temperature, fanPercentage: fanPercentage)
        case let .module(sample) where sample.metric == .battery:
            measurement = .battery(.init(level: sample.fraction, minutes: sample.batteryMinutes,
                                         onBattery: sample.isBatteryPowered, charging: sample.isCharging,
                                         held: sample.isChargeHeld, text: sample.text))
        case let .module(sample):
            let showRates = sample.metric == .disk && view.style == .speed
            measurement = .moduleValue(module: sample.metric.widgetModule, text: sample.text, lines: sample.lines,
                                       fraction: sample.fraction, readRate: sample.readRate, writeRate: sample.writeRate,
                                       readText: showRates ? diskRateFormat.speed(sample.readRate) : nil,
                                       writeText: showRates ? diskRateFormat.speed(sample.writeRate) : nil)
        case .unavailable:
            sensorSample = nil
            measurement = nil
        }
        return present(measurement)
    }

    private func present(_ measurement: WidgetMeasurement?) -> Bool {
        guard view.update(measurement) else { return false }
        let size = view.intrinsicContentSize
        if view.frame.size != size { view.setFrameSize(size) }
        return true
    }

}
