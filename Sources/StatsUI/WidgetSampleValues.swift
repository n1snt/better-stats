import Foundation

extension WidgetMeasurement {
    var usage: Double? {
        let value: Double?
        switch self {
        case let .cpu(usage, _, _, _, _, _), let .ram(usage, _, _, _, _, _): value = usage
        case let .moduleValue(_, _, _, fraction, _, _, _, _): value = fraction
        case let .battery(reading): return reading.level
        default: return nil
        }
        return value.flatMap { (0...1).contains($0) ? $0 : nil }
    }

    var pressure: WidgetPressure? {
        if case let .ram(_, pressure, _, _, _, _) = self { pressure } else { nil }
    }

    var lines: [String] {
        switch self {
        case let .moduleValue(_, _, lines, _, _, _, _, _), let .sensors(_, lines, _): lines
        case let .ram(_, _, free, used, _, _): [free ?? "—", used ?? "—"]
        default: []
        }
    }

    var text: String? {
        switch self {
        case let .moduleValue(_, text, _, _, _, _, _, _), let .network(_, _, text, _, _, _), let .sensors(text, _, _): text
        case let .ram(_, _, _, used, _, _): used
        case let .battery(reading): reading.text
        default: nil
        }
    }

    var rates: WidgetRates {
        switch self {
        case let .moduleValue(_, _, _, _, input, output, _, _): WidgetRates(output: output, input: input)
        case let .network(output, input, _, _, _, _): WidgetRates(output: output, input: input)
        default: WidgetRates()
        }
    }

    var rateText: (output: String, input: String) {
        let rates = self.rates
        switch self {
        case let .network(_, _, _, _, up, down), let .moduleValue(.disk, _, _, _, _, _, down, up):
            return (rates.output == nil ? "—" : up ?? WidgetRates.format(rates.output),
                    rates.input == nil ? "—" : down ?? WidgetRates.format(rates.input))
        default: return (WidgetRates.format(rates.output), WidgetRates.format(rates.input))
        }
    }

    func bars(options: Set<WidgetOption>) -> [Double?] {
        let values: [Double?]
        switch self {
        case let .cpu(_, _, _, cores, logical, _) where options.contains(.perCore):
            values = options.contains(.hyperthreads) && !logical.isEmpty ? logical : cores
        case let .sensors(_, _, fans): values = fans
        default: values = [usage]
        }
        return values.map { $0.flatMap { (0...1).contains($0) ? $0 : nil } }
    }

    var slices: [Double] {
        guard let usage else { return [] }
        let values: [Double]
        switch self {
        case let .cpu(_, system?, user?, _, _, _): values = [system, user]
        case let .ram(_, _, _, _, segments, _) where !segments.isEmpty:
            guard segments.count == 3 else { return [] }
            values = segments
        case .cpu(_, _?, nil, _, _, _), .cpu(_, nil, _?, _, _, _): return []
        default: return [usage]
        }
        guard values.allSatisfy({ (0...1).contains($0) }), abs(values.reduce(0, +) - usage) < 1e-8 else { return [] }
        return values
    }
}

struct WidgetRates: Equatable {
    let output, input: Double?

    init(output: Double? = nil, input: Double? = nil) {
        self.output = output.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        self.input = input.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
    }

    static func format(_ value: Double?) -> String {
        guard let bytes = value else { return "—" }
        let (number, suffix): (String, String) = switch bytes {
        case ..<1e3: ("0", "KB/s")
        case ..<1e6: (String(format: "%.0f", bytes / 1e3), "KB/s")
        case ..<1e8: (String(format: "%.1f", bytes / 1e6), "MB/s")
        case ..<1e9: (String(format: "%.0f", bytes / 1e6), "MB/s")
        case ..<1e12: (String(format: "%.1f", bytes / 1e9), "GB/s")
        default: (String(format: "%.1f", bytes / 1e12), "TB/s")
        }
        return "\(number) \(suffix)"
    }

}
