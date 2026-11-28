import Darwin
import Foundation
import MonitoringCore
import PopupUI

struct DiskProcesses {
    private var previous: [pid_t: (start: UInt64, io: DiskCounters)] = [:]

    mutating func read(limit: Int, format: DiskRateFormat) -> PopupSection {
        let title = "Top processes"
        let estimate = proc_listallpids(nil, 0)
        var current: [pid_t: (start: UInt64, io: DiskCounters)] = [:]
        defer { previous = current }
        guard estimate > 0, estimate < Int32.max / 8 else { return .init(title: title, rows: [.init("Process list unavailable", nil)]) }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard count > 0, count < pids.count else { return .init(title: title, rows: [.init("Process list unavailable", nil)]) }
        var active: [(pid: pid_t, read: Double, write: Double)] = []
        var measured = false
        for pid in pids.prefix(Int(count)) where pid > 0 {
            var usage = rusage_info_v2()
            let result = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) }
            }
            guard result == 0 else { continue }
            let io = DiskCounters(read: usage.ri_diskio_bytesread, written: usage.ri_diskio_byteswritten,
                                  time: DispatchTime.now().uptimeNanoseconds)
            current[pid] = (usage.ri_proc_start_abstime, io)
            guard let old = previous[pid], old.start == usage.ri_proc_start_abstime else { continue }
            let rates = io.rates(since: old.io)
            guard let r = rates.read, let w = rates.write else { continue }
            measured = true
            if max(r, w) > 0 { active.append((pid, r, w)) }
        }
        guard !current.isEmpty else { return .init(title: title, rows: [.init("Process list unavailable", nil)]) }
        guard measured else { return .loading(title: title, message: "Collecting disk activity…", reservingRows: limit) }
        let rows = active.sorted {
            let a = max($0.read, $0.write), b = max($1.read, $1.write)
            return a == b ? min($0.read, $0.write) > min($1.read, $1.write) : a > b
        }.prefix(limit).map { row -> PopupRow in
            var name = [CChar](repeating: 0, count: 256)
            let length = proc_name(row.pid, &name, UInt32(name.count))
            let label = length > 0 ? String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self) : "PID \(row.pid)"
            return PopupRow(label, "R \(format.speed(row.read) ?? "—") · W \(format.speed(row.write) ?? "—")", processID: row.pid,
                            processStart: current[row.pid].map { .absolute($0.start) })
        }
        return .init(title: title, rows: rows.isEmpty ? [.init("No active processes", nil)] : rows)
    }
}
