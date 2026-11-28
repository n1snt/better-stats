import Darwin
import Foundation

public struct CPUProcess: Sendable {
    public let pid: pid_t
    public let name: String
    public let startSeconds, startMicroseconds: UInt64
    /// One fully occupied core is 100%; a multithreaded process can exceed 100%.
    public let usagePercent: Double
}

/// Keep one reader while the process list is visible; discard it when the popup closes.
public final class CPUProcessReader: @unchecked Sendable {
    struct Counter {
        let startSeconds, startMicroseconds, cpuTicks, time: UInt64

        func percent(since old: Self) -> Double? {
            guard startSeconds == old.startSeconds, startMicroseconds == old.startMicroseconds,
                  cpuTicks >= old.cpuTicks, time > old.time else { return nil }
            return Double(cpuTicks - old.cpuTicks) / Double(time - old.time) * 100
        }
    }

    private let lock = NSLock()
    private var previous = [pid_t: Counter]()

    public init() {}

    /// The first scan establishes the baseline and throws `noInterval`, without blocking for a second scan.
    public func read(limit: Int = 8) throws -> [CPUProcess] {
        lock.lock()
        defer { lock.unlock() }
        guard limit > 0 else { previous.removeAll(); return [] }
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0, estimate < Int32.max / 8 else { throw CPUReadError.processListUnavailable }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let capacity = Int32(pids.count * MemoryLayout<pid_t>.stride)
        let count = proc_listallpids(&pids, capacity)
        guard count > 0, count < pids.count else { throw CPUReadError.processListUnavailable }
        var current = [pid_t: Counter]()
        var rows = [CPUProcess]()
        for pid in pids.prefix(Int(count)) {
            var info = proc_taskallinfo()
            let bytes = Int32(MemoryLayout.size(ofValue: info))
            guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, bytes) == bytes,
                  info.pbsd.pbi_pid == UInt32(exactly: pid) else { continue }
            let (ticks, overflow) = info.ptinfo.pti_total_user.addingReportingOverflow(info.ptinfo.pti_total_system)
            guard !overflow else { continue }
            let sample = Counter(startSeconds: info.pbsd.pbi_start_tvsec, startMicroseconds: info.pbsd.pbi_start_tvusec,
                                 cpuTicks: ticks, time: mach_absolute_time())
            current[pid] = sample
            guard let old = previous[pid], let percent = sample.percent(since: old) else { continue }
            let name = Self.name(info.pbsd.pbi_name) ?? Self.name(info.pbsd.pbi_comm)
            guard let name else { continue }
            rows.append(CPUProcess(pid: pid, name: name, startSeconds: sample.startSeconds,
                                   startMicroseconds: sample.startMicroseconds, usagePercent: percent))
        }
        previous = current
        guard !current.isEmpty else { throw CPUReadError.processListUnavailable }
        guard !rows.isEmpty else { throw CPUReadError.noInterval }
        return Array(rows.sorted {
            $0.usagePercent == $1.usagePercent ? $0.pid < $1.pid : $0.usagePercent > $1.usagePercent
        }.prefix(limit))
    }

    private static func name<T>(_ chars: T) -> String? {
        withUnsafeBytes(of: chars) {
            let bytes = $0.prefix(while: { $0 != 0 })
            return bytes.isEmpty ? nil : String(decoding: bytes, as: UTF8.self)
        }
    }
}
