import AppKit

extension MenuBarStyle {
    @MainActor func face(for module: WidgetModule, sample: WidgetMeasurement?, options: Set<WidgetOption>,
                         tint: NSColor, automatic: Bool, ramFormat: RAMWidgetText.Format?) -> WidgetFace {
        func percent() -> String? { sample?.usage.map { "\(Int(($0 * 100).rounded()))%" } }
        switch self {
        case .mini:
            let value = module == .sensors || module == .gpu ? sample?.text ?? percent() : percent()
            return .mini(value ?? "—")
        case .barChart:
            if options.contains(.clusters), !options.contains(.perCore), case let .cpu(_, _, _, _, _, groups) = sample {
                return groups.isEmpty ? .text("—") : .gauge(.clusters(groups))
            }
            if options.contains(.splitValue), !options.contains(.perCore) {
                guard let slices = sample?.slices, slices.count > 1 else { return .text("—") }
                return .gauge(.splitBar(slices))
            }
            let bars = sample?.bars(options: options) ?? []
            return bars.contains(where: { $0 != nil }) ? .gauge(.bars(bars)) : .text("—")
        case .pieChart, .tachometer:
            guard let slices = sample?.slices, !slices.isEmpty else { return .text("—") }
            return .gauge(.slices(slices, half: self == .tachometer))
        case .battery:
            guard let usage = sample?.usage else { return .text("—") }
            return .gauge(.battery(usage, percentage: options.contains(.showPercentage)))
        case .batteryDetails:
            guard options.contains(.showDetails), let lines = sample?.lines, !lines.isEmpty else { return .text(percent() ?? "—") }
            return .stack(lines)
        case .state:
            if case let .network(_, _, _, connected?, _, _) = sample {
                return .gauge(.dot(connected ? "Connected" : "Disconnected", connected ? .systemGreen : .systemRed))
            }
            switch sample?.pressure {
            case .normal: return .gauge(.dot("Normal", .systemGreen))
            case .warning: return .gauge(.dot("Warning", .systemOrange))
            case .critical: return .gauge(.dot("Critical", .systemRed))
            case nil: return .text("—")
            }
        case .text:
            if let ramFormat, case let .ram(_, _, _, _, _, fields?) = sample { return .text(ramFormat.render(fields)) }
            return .text(sample?.text ?? "—")
        case .memory:
            let lines = sample?.lines ?? []
            return .memory(lines.first ?? "—", lines.dropFirst().first ?? "—")
        case .speed:
            let rates = sample?.rates ?? WidgetRates()
            func arrowColor(_ value: Double?, _ ink: NSColor) -> NSColor {
                guard let value, value >= 1024 else { return .labelColor }
                return automatic ? ink : tint
            }
            let (up, down) = sample?.rateText ?? ("—", "—")
            return .speed(up, arrowColor(rates.output, .systemRed), down, arrowColor(rates.input, .systemBlue))
        case .stack:
            let lines = sample?.lines ?? []
            let values = lines.isEmpty ? [sample?.text ?? "—"] : lines
            if module == .sensors, lines.isEmpty { return .stack(["—"]) }
            return options.contains(.singleRow) ? .text(values.joined(separator: "  ")) : .stack(values)
        case .lineChart: return .line
        case .networkChart: return .activity
        case .label: return .label
        case .icon: return .icon
        }
    }
}
