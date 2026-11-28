import Foundation
import PopupUI

extension MetricReading {
    func previewSections(history: PopupHistory, units: PopupUnits) -> [PopupSection] {
        func percent(_ value: Double?) -> String? {
            guard let value, (0...1).contains(value) else { return nil }
            return value.formatted(.percent.precision(.fractionLength(0)))
        }
        func rate(_ value: Double?) -> String? {
            guard let value, value >= 0, let bytes = Int64(exactly: value.rounded()) else { return nil }
            return bytes == 0 ? "0 B/s" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .decimal) + "/s"
        }
        func historySections() -> [PopupSection] {
            switch metric {
            case .gpu: [.init(title: "GPU utilization history", chart: history.chart(unit: "%"))]
            case .cpu, .ram: [.init(title: "Usage history", chart: history.chart(unit: "%"))]
            case .disk:
                [.init(title: "Read history", chart: history.chart(unit: " B/s")),
                 .init(title: "Write history", chart: history.chart(unit: " B/s", second: true))]
            case .network: networkSections(nil, history: history, units: units).filter { $0.chart != nil }
            default: []
            }
        }
        switch self {
        case let .cpu(sample):
            return [.init(title: "CPU", rows: [.init("Total load", percent(sample.totalUsage))])] +
                cpuSections(sample, history: history, units: units).filter { $0.title != "Frequency" }
        case let .ram(sample):
            return [.init(title: "RAM", rows: [.init("Memory usage", percent(sample.usage))])] +
                ramSections(sample, history: history)
        case let .network(sample):
            return networkSections(sample, history: history, units: units).filter { $0.title != "Top processes" }
        case let .module(sample) where sample.metric == .gpu:
            let details = sample.sections.first { $0.title == "Graphics processor" }
            return [details ?? .init(title: "Graphics processor", rows: [.init("GPU utilization", percent(sample.fraction))])] +
                historySections() + sample.sections.filter { $0.chart != nil }
        case let .module(sample) where sample.metric == .disk:
            return [.init(title: "Disk", rows: [.init("Space used", percent(sample.fraction)),
                                                .init("Read", rate(sample.readRate)), .init("Write", rate(sample.writeRate))])] +
                historySections() + sample.sections.filter { $0.visibilityTitle != "Top processes" }
        case .unavailable:
            return [.init(title: "Live preview", rows: [.init("\(metric.rawValue) reading", nil)])] + historySections()
        default: return []
        }
    }
}
