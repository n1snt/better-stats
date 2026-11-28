import Foundation
import IOKit
import MonitoringCore
import PopupUI

struct GPUProcesses {
    struct Client {
        let pid: Int32
        let name: String
        let queues: Int
        let nanos: UInt64

        init?(creator: String, usage: Any?) {
            guard creator.hasPrefix("pid "), let queues = usage as? [[String: Any]], !queues.isEmpty else { return nil }
            let parts = creator.dropFirst(4).split(separator: ",", maxSplits: 1)
            guard let first = parts.first, let pid = Int32(first.trimmingCharacters(in: .whitespaces)), pid > 0 else { return nil }
            var total: UInt64 = 0
            for queue in queues {
                guard let count = hardwareCounter(queue["accumulatedGPUTime"]) else { return nil }
                let (next, overflow) = total.addingReportingOverflow(count)
                guard !overflow else { return nil }
                total = next
            }
            self.pid = pid
            self.name = parts.count == 2 ? parts[1].trimmingCharacters(in: .whitespaces) : "\(pid)"
            self.nanos = total
            self.queues = queues.count
        }
    }
    private var previous: (time: UInt64, clients: [UInt64: Client])?
    private(set) var rows: [PopupRow] = []

    mutating func sample(service: io_service_t, now: UInt64, interval: Int, limit: Int) -> PopupSection {
        let title = "Top processes"
        if let previous, now > previous.time, Double(now - previous.time) / 1e9 < Double(interval) {
            return rows.isEmpty ? .loading(title: title, message: "Collecting GPU activity…", reservingRows: limit)
                : PopupSection(title: title, rows: Array(rows.prefix(limit)))
        }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(service, kIOServicePlane, &iterator) == KERN_SUCCESS else {
            self = Self()
            return PopupSection(title: title, rows: [PopupRow("Process list unavailable", nil)])
        }
        defer { IOObjectRelease(iterator) }
        var clients: [UInt64: Client] = [:]
        while case let child = IOIteratorNext(iterator), child != 0 {
            defer { IOObjectRelease(child) }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(child, &id) == KERN_SUCCESS,
                  let creator = IORegistryEntryCreateCFProperty(child, "IOUserClientCreator" as CFString, nil, 0)?.takeRetainedValue() as? String,
                  let usage = IORegistryEntryCreateCFProperty(child, "AppUsage" as CFString, nil, 0)?.takeRetainedValue(),
                  let client = Client(creator: creator, usage: usage) else { continue }
            clients[id] = client
        }
        guard IOIteratorIsValid(iterator) != 0 else {
            self = Self()
            return PopupSection(title: title, rows: [PopupRow("Process list unavailable", nil)])
        }
        defer { previous = (now, clients) }
        guard let previous, now > previous.time else {
            rows = []
            return .loading(title: title, message: "Collecting GPU activity…", reservingRows: limit)
        }
        var activity = [Int32: (name: String, percent: Double)]()
        for (key, client) in clients {
            guard let old = previous.clients[key], old.pid == client.pid, old.queues == client.queues, client.nanos >= old.nanos else { continue }
            let percent = Double(client.nanos - old.nanos) / Double(now - previous.time) * 100
            activity[client.pid, default: (client.name, 0)].percent += percent
        }
        rows = activity.sorted {
            $0.value.percent == $1.value.percent ? $0.key < $1.key : $0.value.percent > $1.value.percent
        }.prefix(15).map { PopupRow($0.value.name, String(format: "%.1f%%", $0.value.percent), processID: $0.key) }
        if rows.isEmpty { rows = [PopupRow("No measurable processes", nil)] }
        return PopupSection(title: title, rows: Array(rows.prefix(limit)))
    }
}
