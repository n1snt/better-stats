import AppKit
import MonitoringCore
import SensorsFeature
import StatsUI

extension Metric {
    var widgetModule: WidgetModule {
        switch self {
        case .cpu: .cpu
        case .ram: .ram
        case .network: .network
        case .sensors: .sensors
        }
    }
}

@MainActor
struct MetricWidget {
    let view: MenuBarWidget
    var width: CGFloat { view.intrinsicContentSize.width }

    init(_ metric: Metric, style: MenuBarStyle?) {
        view = MenuBarWidget(module: metric.widgetModule, style: style)
    }

    @discardableResult
    func update(_ reading: MetricReading) -> Bool {
        let measurement: WidgetMeasurement?
        switch reading {
        case let .cpu(value): measurement = .cpu(usage: value.totalUsage)
        case let .ram(value):
            let pressure: WidgetPressure? = switch value.pressure {
            case .normal: .normal
            case .warning: .warning
            case .critical: .critical
            case nil: nil
            }
            measurement = .ram(usage: value.usage, pressure: pressure)
        case let .network(value):
            measurement = .network(uploadBytesPerSecond: value.sentBytesPerSecond,
                                   downloadBytesPerSecond: value.receivedBytesPerSecond)
        case let .sensors(value):
            let text = value.selected.flatMap(Self.text)
            measurement = .sensors(selected: text, stack: text.map { [$0] } ?? [])
        case .unavailable: measurement = nil
        }
        guard view.update(measurement) else { return false }
        let size = view.intrinsicContentSize
        if view.frame.size != size { view.setFrameSize(size) }
        return true
    }

    private static func text(_ reading: SensorReading) -> String? {
        guard let value = reading.value else { return nil }
        if reading.unit == .rpm, let maximum = reading.maximumRPM, maximum > 0 {
            return "\(Int((value / maximum * 100).rounded()))%"
        }
        let suffix = reading.unit == .celsius ? "°" : reading.unit.rawValue
        return "\(Int(value.rounded()))\(suffix)"
    }
}
