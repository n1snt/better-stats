import AppKit
import Darwin

public struct RAMProcess: Sendable {
    public let pid: pid_t
    public let name: String
    public let bytes: Int64
    public let startTime: UInt64?

    init(pid: pid_t, name: String, bytes: Int64, startTime: UInt64? = nil) {
        self.pid = pid
        self.name = name
        self.bytes = bytes
        self.startTime = startTime
    }
    public var formattedMemory: String {
        bytes == 0 ? "0 KB" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)
    }
}

extension RAMReader {
    /// Explicit demand only; the regular RAM sample never enumerates tasks.
    public func topProcesses(limit: Int, combined: Bool = false) async throws -> [RAMProcess] {
        guard limit > 0 else { return [] }
        var starts = [pid_t: UInt64]()
        let rows = try processIDs().compactMap { pid -> (pid_t, Int64)? in
            var info = rusage_info_v1()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V1, $0)
                }
            }
            // Tasks can exit or deny access mid-snapshot; neither means zero footprint.
            guard status == 0, let bytes = Int64(exactly: info.ri_phys_footprint) else { return nil }
            if info.ri_proc_start_abstime > 0 { starts[pid] = info.ri_proc_start_abstime }
            return (pid, bytes)
        }
        guard !rows.isEmpty else { throw RAMReadError.processListUnavailable }
        let ranked = try ranked(rows, limit: limit) { pid in
            guard combined, let owner = responsiblePID?(pid), owner >= 0 else { return pid }
            return owner
        }
        let details = ranked.map { row in
            (commandName(row.pid) ?? (row.pid != row.first ? commandName(row.first) : nil), starts[row.pid])
        }
        return await MainActor.run {
            zip(ranked, details).map { row, detail in
                let app = NSRunningApplication(processIdentifier: row.pid)?.localizedName
                return RAMProcess(pid: row.pid, name: displayName(command: detail.0, app: app) ?? "PID \(row.pid)",
                                  bytes: row.bytes, startTime: detail.1)
            }
        }
    }
}

private func processIDs() throws -> [pid_t] {
    let estimate = proc_listallpids(nil, 0)
    guard estimate > 0 else { throw RAMReadError.processListUnavailable }
    var capacity = Int(estimate) + 32
    for _ in 0..<3 {
        guard let byteCount = Int32(exactly: capacity * MemoryLayout<pid_t>.stride) else {
            throw RAMReadError.processListUnavailable
        }
        var pids = [pid_t](repeating: 0, count: capacity)
        let count = proc_listallpids(&pids, byteCount)
        guard count > 0 else { throw RAMReadError.processListUnavailable }
        if count < capacity { return Array(pids.prefix(Int(count))) }
        capacity *= 2
    }
    throw RAMReadError.processListUnavailable
}

private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t
private let responsiblePID: ResponsiblePID? =
    dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        .map { unsafeBitCast($0, to: ResponsiblePID.self) }

func ranked(_ rows: [(pid_t, Int64)], limit: Int, owner: (pid_t) -> pid_t) throws -> [(pid: pid_t, first: pid_t, bytes: Int64)] {
    var groups = [pid_t: (first: pid_t, bytes: Int64)]()
    for (pid, bytes) in rows {
        let key = owner(pid)
        let group = groups[key] ?? (pid, 0)
        let (sum, overflow) = group.bytes.addingReportingOverflow(bytes)
        guard !overflow, bytes >= 0 else { throw RAMReadError.invalidSample }
        groups[key] = (group.first, sum)
    }
    return groups.sorted {
        $0.value.bytes == $1.value.bytes ? $0.key < $1.key : $0.value.bytes > $1.value.bytes
    }.prefix(limit).map { ($0.key, $0.value.first, $0.value.bytes) }
}

func displayName(command: String?, app: String?) -> String? {
    if command?.contains("com.apple.Virtua") == true, app?.contains("Docker") == true { return "Docker" }
    return app ?? command
}

private func commandName(_ pid: pid_t) -> String? {
    var buffer = [UInt8](repeating: 0, count: Int(MAXPATHLEN))
    let length = proc_name(pid, &buffer, UInt32(buffer.count))
    return length > 0 ? String(decoding: buffer.prefix(Int(length)).prefix(while: { $0 != 0 }), as: UTF8.self) : nil
}
