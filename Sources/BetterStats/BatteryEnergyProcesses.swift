import Darwin
import Foundation
import PopupUI

/// Recent energy use, not lifetime energy or a CPU-usage proxy.
struct BatteryEnergyProcesses {
    struct Counter {
        let start: UInt64, nanojoules: UInt64
        func watts(since old: Self, seconds: Double) -> Double? {
            guard start == old.start, nanojoules >= old.nanojoules, seconds > 0, seconds.isFinite else { return nil }
            return Double(nanojoules - old.nanojoules) / 1e9 / seconds
        }
    }
    private var previous: [pid_t: Counter] = [:]
    private var timestamp: TimeInterval?

    mutating func section(limit: Int) -> PopupSection {
        let title = "Top processes"
        let unavailable = PopupSection(title: title, rows: [PopupRow("Energy use", nil)])
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0, estimate < Int32.max / 8 else { self = Self(); return unavailable }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let bytes = Int32(pids.count * MemoryLayout<pid_t>.stride)
        let count = proc_listallpids(&pids, bytes)
        guard count > 0, count < pids.count else { self = Self(); return unavailable }
        let now = ProcessInfo.processInfo.systemUptime
        var counters = [pid_t: Counter](), ranked = [(pid: pid_t, watts: Double)]()
        for pid in pids.prefix(Int(count)) {
            var info = rusage_info_v6()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V6, $0) }
            }
            // Some hardware/OS combinations don't export per-task energy counters.
            guard status == 0, info.ri_energy_nj > 0 else { continue }
            let counter = Counter(start: info.ri_proc_start_abstime, nanojoules: info.ri_energy_nj)
            counters[pid] = counter
            if let old = previous[pid], let timestamp, let watts = counter.watts(since: old, seconds: now - timestamp) {
                ranked.append((pid, watts))
            }
        }
        previous = counters
        timestamp = now
        guard !counters.isEmpty else { return unavailable }
        guard !ranked.isEmpty else { return .loading(title: title, message: "Measuring energy use…", reservingRows: limit) }
        let rows = ranked.sorted { $0.watts == $1.watts ? $0.pid < $1.pid : $0.watts > $1.watts }.prefix(limit).map { row in
            var buffer = [UInt8](repeating: 0, count: Int(MAXPATHLEN))
            let length = proc_name(row.pid, &buffer, UInt32(buffer.count))
            let name = length > 0 ? String(decoding: buffer.prefix(Int(length)).prefix(while: { $0 != 0 }), as: UTF8.self) : "PID \(row.pid)"
            return PopupRow(name, row.watts.formatted(.number.precision(.fractionLength(3))) + " W", processID: row.pid)
        }
        return PopupSection(title: title, rows: rows)
    }
}
