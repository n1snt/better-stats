import MonitoringCore
import StatsUI

@MainActor
func combinedSummaryValue(_ reading: MetricReading?, widgets: [MetricWidget]) -> String {
    guard let reading else { return "Unavailable" }
    if case .unavailable = reading { return "Unavailable" }
    if let numeric = widgets.first(where: { $0.view.style != .icon && $0.view.style != .label }) {
        return numeric.view.spokenValue
    }
    // Labels and icons carry no value. Show the existing sample without creating a hidden widget or reader.
    func percent(_ value: Double?) -> String? {
        guard let value, (0...1).contains(value) else { return nil }
        return "\(Int((value * 100).rounded()))%"
    }
    switch reading {
    case let .cpu(sample): return percent(sample.totalUsage) ?? "Unavailable"
    case let .ram(sample): return percent(sample.usage) ?? "Unavailable"
    case let .network(sample):
        guard let options = widgets.first?.networkOptions else { return "Unavailable" }
        return "Upload \(options.speed(sample.sentBytesPerSecond) ?? "Unavailable"), download \(options.speed(sample.receivedBytesPerSecond) ?? "Unavailable")"
    case let .sensors(sample):
        guard let widget = widgets.first,
              case let .sensors(value, values, _) = sensorWidgetMeasurement(sample, temperature: widget.temperature, fanPercentage: widget.fanPercentage)
        else { return "Unavailable" }
        return value ?? values.first ?? "Unavailable"
    case let .module(sample):
        return sample.text ?? sample.lines.first ?? percent(sample.fraction) ?? "Unavailable"
    case .unavailable: return "Unavailable"
    }
}
