import CPUFeature
import Foundation
import PopupUI
import RAMFeature

struct CPUDetails: Sendable {
    enum Frequency: Sendable {
        case collecting, measured(CPUFrequencySample?)

        func text(for cluster: CPUCluster? = nil) -> String? {
            switch self {
            case .collecting: return "Loading…"
            case let .measured(sample):
                let mhz: Double? = switch cluster {
                case .efficiency: sample?.eCoreMHz
                case .performance: sample?.pCoreMHz
                case .super: sample?.sCoreMHz
                case nil: sample?.valueMHz
                }
                guard let mhz, mhz > 0, let rounded = Int(exactly: mhz.rounded()) else { return nil }
                return "\(rounded) MHz"
            }
        }
    }

    let temperatureCelsius: Double?
    let frequency: Frequency
    let limits: CPUPowerLimits?
}

func cpuSummary(_ sample: CPUSample?, details: CPUDetails?, units: PopupUnits, uptime: String?) -> PopupSummary {
    let segments: [PopupSummary.Segment] = sample.map {
        [.init($0.systemLoad, .red), .init($0.userLoad, .blue)]
    } ?? []
    let temperature = details?.temperatureCelsius.map {
        units.degrees($0).formatted(.number.precision(.fractionLength(0))) + units.temperature.symbol
    }
    var rows: [PopupSummary.Detail] = [.init("thermometer", "Temperature", details == nil ? "Loading…" : temperature)]
    #if arch(arm64)
    let frequency = (details?.frequency ?? .collecting).text()
    rows.append(.init("waveform.path.ecg", "Frequency", frequency))
    #endif
    rows.append(.init("clock", "Uptime", uptime))
    return PopupSummary(title: "CPU usage", usage: sample?.totalUsage, segments: segments, details: rows)
}

func ramSummary(_ sample: RAMSample?) -> PopupSummary {
    let segments: [PopupSummary.Segment] = sample.map { value in
        let total = Double(value.total)
        return [.init(Double(value.app) / total, .blue), .init(Double(value.wired) / total, .orange),
                .init(Double(value.compressed) / total, .pink)]
    } ?? []
    func bytes(_ value: Int64?) -> String? {
        value.map { $0 == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory) }
    }
    return PopupSummary(title: "Memory usage", usage: sample?.usage, segments: segments, details: [
        .init("memorychip", "Used memory", bytes(sample?.used)),
        .init("waveform.path.ecg", "Memory pressure", sample?.pressurePercentage.map { "\($0)%" }),
        .init("arrow.left.arrow.right", "Swap used", bytes(sample?.swap?.used))
    ])
}
