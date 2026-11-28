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
final class MetricWidget {
    let view: MenuBarWidget
    var width: CGFloat { view.intrinsicContentSize.width }
    private var selectedSensor: SensorReading?
    var temperature: UnitTemperature = .celsius {
        didSet {
            if temperature != oldValue, let selectedSensor { _ = present(sensorMeasurement(selectedSensor)) }
        }
    }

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
            selectedSensor = value.selected
            measurement = sensorMeasurement(value.selected)
        case .unavailable:
            selectedSensor = nil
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

    private func sensorMeasurement(_ reading: SensorReading?) -> WidgetMeasurement {
        let text = reading.flatMap(text(for:))
        return .sensors(selected: text, stack: text.map { [$0] } ?? [])
    }

    private func text(for reading: SensorReading) -> String? {
        guard var value = reading.value, value.isFinite else { return nil }
        let suffix: String
        if reading.unit == .celsius {
            value = Measurement(value: value, unit: UnitTemperature.celsius).converted(to: temperature).value
            suffix = "°" // Stats' Mini and Stack omit the unit letter.
        } else if reading.unit == .rpm, let maximum = reading.maximumRPM {
            guard maximum.isFinite, maximum > 0 else { return nil }
            value = value / maximum * 100
            suffix = "%"
        } else {
            suffix = reading.unit.rawValue
        }
        guard let integer = Int(exactly: value.rounded()) else { return nil }
        return "\(integer)\(suffix)"
    }
}
