import CPUFeature
import MonitoringCore
import PopupUI
import RAMFeature

actor ProcessLists {
    private var cpu: CPUProcessReader?

    func endCPUList() { cpu = nil }

    /// A CPU ranking needs two snapshots; nil means its baseline is still being collected.
    func rows(for metric: Metric, limit: Int, combined: Bool) async -> [PopupRow]? {
        guard limit > 0 else { return [] }
        do {
            switch metric {
            case .cpu:
                let reader = cpu ?? CPUProcessReader()
                cpu = reader
                return try reader.read(limit: limit).map {
                    PopupRow($0.name, "\($0.usagePercent.formatted(.number.precision(.fractionLength(1))))%", processID: $0.pid)
                }
            case .ram:
                return try await RAMReader().topProcesses(limit: limit, combined: combined).map {
                    PopupRow($0.name, $0.formattedMemory, processID: $0.pid)
                }
            default: return []
            }
        } catch CPUReadError.noInterval {
            return nil
        } catch {
            return [PopupRow("Process list unavailable", nil)]
        }
    }
}
