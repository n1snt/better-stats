import CPUFeature
import Foundation
import PopupUI
import RAMFeature

private func percent(_ fraction: Double?) -> String? {
    guard let fraction, (0...1).contains(fraction) else { return nil }
    return fraction.formatted(.percent.precision(.fractionLength(0)))
}

func cpuSections(_ sample: CPUSample?, history: PopupHistory, units: PopupUnits) -> [PopupSection] {
    var sections = [
        PopupSection(title: "CPU usage", rows: [PopupRow("Usage", percent(sample?.totalUsage))]),
        PopupSection(title: "Usage history", chart: history.chart(unit: "%"))
    ]
    var details = [PopupRow("System", percent(sample?.systemLoad)), PopupRow("User", percent(sample?.userLoad)),
                   PopupRow("Idle", percent(sample?.idleLoad))]
    let clusters: [CPUCluster] = [.efficiency, .performance, .super]
    for cluster in clusters where sample?.perCore.contains(where: { $0.cluster == cluster }) == true {
        details.append(PopupRow("\(cluster.rawValue.capitalized) cores", percent(sample?.clusterUsage[cluster])))
    }
    sections.append(PopupSection(title: "Details", rows: details))
    let average = sample?.loadAverages
    let averages = [("1 minute", average?.oneMinute), ("5 minutes", average?.fiveMinutes), ("15 minutes", average?.fifteenMinutes)]
    sections.append(PopupSection(title: "Average load", rows: averages.map {
        PopupRow($0.0, $0.1?.formatted(.number.precision(.fractionLength(2))))
    }))
    if let cores = sample?.coreUsage(showHyperthreads: units.showThreads), !cores.isEmpty {
        sections.append(PopupSection(title: "Per-core usage", rows: cores.enumerated().map {
            PopupRow("Core \($0.offset + 1)", percent($0.element))
        }))
    }
    return sections
}

func ramSections(_ sample: RAMSample?, history: PopupHistory) -> [PopupSection] {
    func bytes(_ label: String, _ value: Int64?) -> PopupRow {
        PopupRow(label, value.map { $0 == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: $0, countStyle: .memory) })
    }
    let pressure: String? = switch sample?.pressure {
    case .normal: "Normal"
    case .warning: "Warning"
    case .critical: "Critical"
    case nil: nil
    }
    return [
        PopupSection(title: "Memory", rows: [PopupRow("Usage", percent(sample?.usage)),
                                             PopupRow("Memory pressure", pressure),
                                             PopupRow("Pressure percentage", sample?.pressurePercentage.map { "\($0)%" })]),
        PopupSection(title: "Usage history", chart: history.chart(unit: "%")),
        PopupSection(title: "Details", rows: [
            bytes("Used", sample?.used), bytes("App", sample?.app), bytes("Wired", sample?.wired),
            bytes("Compressed", sample?.compressed), bytes("Free", sample?.free), bytes("Total", sample?.total),
            bytes("Active", sample?.active), bytes("Inactive", sample?.inactive), bytes("Cached", sample?.cache)
        ]),
        PopupSection(title: "Swap", rows: [
            bytes("Used", sample?.swap?.used), bytes("Free", sample?.swap?.free), bytes("Total", sample?.swap?.total),
            PopupRow("Pages swapped in", sample?.swapins.formatted()), PopupRow("Pages swapped out", sample?.swapouts.formatted())
        ])
    ]
}
