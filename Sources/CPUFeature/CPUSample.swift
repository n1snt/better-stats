public enum CPUCluster: String, Sendable {
    case efficiency, performance, `super`
}

public struct CPUCoreSample: Sendable {
    public let id: Int
    public let cluster: CPUCluster?
    /// Includes nice time; nil when this core didn't advance in the interval.
    public let usage: Double?
}

public struct CPULoadAverages: Sendable {
    public let oneMinute: Double
    public let fiveMinutes: Double
    public let fifteenMinutes: Double
}

public struct CPUSample: Sendable {
    /// Stats' total excludes nice time; all loads are fractions, not percentages.
    public let totalUsage: Double
    public let systemLoad: Double
    public let userLoad: Double
    public let idleLoad: Double
    public let perCore: [CPUCoreSample]
    public let clusterUsage: [CPUCluster: Double]
    public let loadAverages: CPULoadAverages?
    let hyperthreadPairs: Bool

    public func coreUsage(showHyperthreads: Bool = false) -> [Double?] {
        guard hyperthreadPairs && !showHyperthreads else { return perCore.map(\.usage) }
        return stride(from: 0, to: perCore.count, by: 2).map { i in
            guard let a = perCore[i].usage, let b = perCore[i + 1].usage else { return nil }
            return (a + b) / 2
        }
    }
}

public enum CPUReadError: Error {
    case machFailure(Int32)
    case invalidCounters
    case noInterval
    case processListUnavailable
}

struct CoreTicks {
    let user, system, idle, nice: UInt32
}

extension CPUSample {
    static func measure(previous: [CoreTicks], current: [CoreTicks], clusters: [Int: CPUCluster],
                        physicalCount: Int?, averages: CPULoadAverages?) throws -> Self {
        guard !current.isEmpty, previous.count == current.count else { throw CPUReadError.invalidCounters }
        var user: UInt64 = 0, system: UInt64 = 0, idle: UInt64 = 0, total: UInt64 = 0
        var cores = [CPUCoreSample]()
        cores.reserveCapacity(current.count)
        for i in current.indices {
            let a = previous[i], b = current[i]
            let u = b.user &- a.user, s = b.system &- a.system, n = b.nice &- a.nice, d = b.idle &- a.idle
            // A small modular delta is a normal tick counter wrap; a huge one indicates a reset.
            guard max(u, s, n, d) <= UInt32(Int32.max) else { throw CPUReadError.invalidCounters }
            let busy = UInt64(u) + UInt64(s) + UInt64(n)
            let all = busy + UInt64(d)
            cores.append(.init(id: i, cluster: clusters[i], usage: all > 0 ? Double(busy) / Double(all) : nil))
            user += UInt64(u); system += UInt64(s); idle += UInt64(d); total += all
        }
        guard total > 0 else { throw CPUReadError.noInterval }
        var grouped = [CPUCluster: Double]()
        if clusters.count == cores.count && cores.allSatisfy({ $0.cluster != nil }) {
            for (cluster, members) in Dictionary(grouping: cores, by: \.cluster) {
                let values = members.compactMap(\.usage)
                if let cluster, values.count == members.count {
                    grouped[cluster] = values.reduce(0, +) / Double(values.count)
                }
            }
        }
        return Self(totalUsage: Double(user + system) / Double(total),
                    systemLoad: Double(system) / Double(total), userLoad: Double(user) / Double(total),
                    idleLoad: Double(idle) / Double(total), perCore: cores, clusterUsage: grouped,
                    loadAverages: averages,
                    hyperthreadPairs: current.count.isMultiple(of: 2) && physicalCount == current.count / 2)
    }
}
