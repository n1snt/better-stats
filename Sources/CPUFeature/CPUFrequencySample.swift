// Residency-weighted frequency follows Stats' CPU FrequencyReader (MIT, Serhiy Mytrovtsiy),
// inspired by shank03/StatsBar, IOReport.swift at e175aa71c914ce882ce2e90163f3eb18262a8e25.
public struct CPUFrequencySample: Sendable {
    public let valueMHz: Double?
    public let eCoreMHz: Double?
    public let pCoreMHz: Double?
    public let sCoreMHz: Double?
}

struct FrequencyChannel {
    let name: String
    let states: [(name: String, ticks: Int64)]

    /// Core Performance States use a CPU label followed by a numeric core identifier.
    func cluster(generation: Int) -> CPUCluster? {
        let id = name.dropFirst(4).utf8
        guard !id.isEmpty, id.allSatisfy({ (48...57).contains($0) }) else { return nil }
        switch name.prefix(4) {
        case "ECPU": return .efficiency
        case "MCPU" where generation >= 5: return .performance
        case "PCPU": return generation >= 5 ? .super : .performance
        default: return nil
        }
    }

    /// An idle interval is valid but has no operating frequency. An unknown layout isn't a reading.
    func activeMHz(table: [Double]) throws -> Double? {
        guard !table.isEmpty, states.allSatisfy({ $0.ticks >= 0 }) else { throw CPUFrequencyError.invalidStates }
        let active = states.drop(while: { ["IDLE", "OFF", "DOWN"].contains($0.name) })
        guard active.count == table.count else { throw CPUFrequencyError.invalidStates }
        var ticks = 0.0, weighted = 0.0
        for (i, state) in active.enumerated() {
            // These channels index voltage states upward and performance ranks downward.
            guard state.name == "V\(i)P\(table.count - 1 - i)" else { throw CPUFrequencyError.invalidStates }
            ticks += Double(state.ticks)
            weighted += Double(state.ticks) * table[i]
        }
        return ticks == 0 ? nil : weighted / ticks
    }
}

enum CPUFrequencyError: Error { case unsupported, missingChannels, missingSnapshot, invalidStates }

struct FrequencyCalibration {
    let generation: Int
    let coreCounts: [CPUCluster: Int]
    let tables: [CPUCluster: [Double]]

    func sample(_ channels: [FrequencyChannel]) -> CPUFrequencySample {
        var frequencies = [CPUCluster: Double]()
        let byCluster = Dictionary(grouping: channels, by: { $0.cluster(generation: generation) })
        for (type, count) in coreCounts {
            guard let table = tables[type], let rows = byCluster[type], rows.count == count,
                  Set(rows.map(\.name)).count == count,
                  let values = try? rows.compactMap({ try $0.activeMHz(table: table) }), !values.isEmpty else { continue }
            frequencies[type] = values.reduce(0, +) / Double(values.count)
        }
        let count = coreCounts.values.reduce(0, +)
        let weighted = frequencies.reduce(0.0) { $0 + $1.value * Double(coreCounts[$1.key]!) }
        return CPUFrequencySample(valueMHz: count > 0 && frequencies.count == coreCounts.count ? weighted / Double(count) : nil,
                                  eCoreMHz: frequencies[.efficiency], pCoreMHz: frequencies[.performance],
                                  sCoreMHz: frequencies[.super])
    }
}
