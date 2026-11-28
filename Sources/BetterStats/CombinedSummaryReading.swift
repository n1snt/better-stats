import Foundation
import MonitoringCore

/// Only constructed for a visible or opening summary. All inputs belong to existing readers.
struct CombinedSummaryReading: Equatable {
    var value = "Unavailable"
    var details: [String] = []
    var fraction: Double?
    var cores: [Double?] = []
    var trend: [Double?] = []
    var outbound: [Double?] = []

    @MainActor init(_ reading: MetricReading?, widget: MetricWidget?, history: PopupHistory?) {
        func percent(_ value: Double?) -> String? {
            guard let value, (0...1).contains(value) else { return nil }
            return "\(Int((value * 100).rounded()))%"
        }
        func bytes(_ value: Int64) -> String { value == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: value, countStyle: .memory) }
        func recent(_ second: Bool = false) -> [Double?] { history?.recentSamples(limit: 32, second: second) ?? [] }
        switch reading {
        case .cpu(let cpu):
            fraction = cpu.totalUsage
            details = ["User \(percent(cpu.userLoad) ?? "—")", "System \(percent(cpu.systemLoad) ?? "—")",
                       "Idle \(percent(cpu.idleLoad) ?? "—")"]
            let clusters = [("E", cpu.clusterUsage[.efficiency]), ("P", cpu.clusterUsage[.performance]),
                            ("S", cpu.clusterUsage[.super])].compactMap { name, usage in
                percent(usage).map { "\(name)-cores \($0)" }
            }
            details += clusters
            cores = cpu.coreUsage()
        case .ram(let ram):
            fraction = ram.usage
            details = ["\(bytes(ram.used)) used", "\(bytes(ram.free)) free"]
            if let swap = ram.swap { details.append("Swap \(bytes(swap.used))") }
            if let pressure = ram.pressure {
                switch pressure {
                case .normal: details.append("Normal pressure")
                case .warning: details.append("Elevated pressure")
                case .critical: details.append("Critical pressure")
                }
            }
        case .network(let net):
            let options = widget?.networkOptions
            value = "↓ \(options?.speed(net.receivedBytesPerSecond) ?? "—")"
            details = ["Upload \(options?.speed(net.sentBytesPerSecond) ?? "—")", net.interfaceName].compactMap { $0 }
            trend = recent()
            outbound = recent(true)
        case .sensors(let sample):
            if let widget, case let .sensors(selected, stack, _) = sensorWidgetMeasurement(sample, temperature: widget.temperature,
                                                                                           fanPercentage: widget.fanPercentage) {
                value = selected ?? stack.first ?? value
                details = zip(sample.stack, stack).prefix(3).compactMap { sensor, text in
                    sensor.key == sample.selected?.key ? nil : "\(sensor.name) \(text)"
                }
            }
            if let name = sample.selected?.name { details.insert(name, at: 0) }
            trend = recent()
        case .module(let sample):
            fraction = sample.fraction
            value = sample.text ?? value
            switch sample.metric {
            case .gpu:
                details = [sample.sourceName].compactMap { $0 }
                if let gpu = sample.sections.first(where: { $0.title == "Graphics processor" }) {
                    details += gpu.rows.compactMap { row in
                        guard row.label == "Display FPS" || row.label == "ANE power" else { return nil }
                        return row.value.map { "\(row.label) \($0)" }
                    }
                }
                trend = recent()
            case .disk:
                let format = widget?.diskRateFormat
                details = [sample.sourceName, sample.lines.first.map { "\($0) free" },
                           "Read \(format?.speed(sample.readRate) ?? "—")   Write \(format?.speed(sample.writeRate) ?? "—")"].compactMap { $0 }
                trend = recent()
                outbound = recent(true)
            case .battery:
                if let status = sample.batteryStatus { details.append(status) }
                if let minutes = sample.batteryMinutes, minutes >= 0 { details.append("\(minutes / 60)h \(minutes % 60)m") }
                if let condition = sample.batteryCondition { details.append(condition) }
            case .clock:
                if let name = sample.clockNames.first { details.append(name) }
                details += zip(sample.clockNames, sample.lines).dropFirst().prefix(3).map { "\($0)  \($1)" }
            case .bluetooth:
                details = sample.bluetoothDevices.prefix(3).map { "\($0.name) \(percent($0.fraction) ?? "—")" }
            default: break
            }
        case .unavailable, nil: break
        }
        if let fraction {
            if let valid = percent(fraction) { value = valid } else { self.fraction = nil }
        }
    }
}
