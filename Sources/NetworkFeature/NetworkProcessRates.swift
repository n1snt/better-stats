import Foundation

public struct NetworkProcessRate: Sendable {
    public let pid: Int32
    public let name: String
    public let receivedBytesPerSecond, sentBytesPerSecond: Double
}

public enum NetworkProcessList: Sendable {
    case hidden, collecting, unavailable, measured([NetworkProcessRate])
}

struct NetworkProcessCounters {
    struct Entry {
        let name: String
        let received, sent: UInt64
    }
    let entries: [Int32: Entry]

    static func read() throws -> Self {
        let (status, output) = try NetworkTool().execute("/usr/bin/nettop", ["-P", "-L", "1", "-n", "-J", "bytes_in,bytes_out"])
        guard status == 0, let text = String(data: output, encoding: .utf8) else {
            throw NetworkReadError.processesUnavailable
        }
        return try Self(text)
    }

    init(_ output: String) throws {
        let lines = output.split(whereSeparator: \.isNewline)
        guard lines.first == ",bytes_in,bytes_out,", lines.count > 1 else { throw NetworkReadError.processesUnavailable }
        var entries: [Int32: Entry] = [:]
        for line in lines.dropFirst() {
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 4, fields.last == "",
                  let sent = UInt64(fields[fields.count - 2]), let received = UInt64(fields[fields.count - 3]) else {
                throw NetworkReadError.processesUnavailable
            }
            let identity = fields.dropLast(3).joined(separator: ",")
            guard let dot = identity.lastIndex(of: "."), let pid = Int32(identity[identity.index(after: dot)...]),
                  pid >= 0, entries[pid] == nil else { throw NetworkReadError.processesUnavailable }
            let name = String(identity[..<dot])
            entries[pid] = Entry(name: name.isEmpty ? "\(pid)" : name, received: received, sent: sent)
        }
        self.entries = entries
    }
}

/// Net counters belong to processes, not an interface. A process exiting must not subtract its lifetime bytes.
struct NetworkProcessMeter {
    private var previous: (NetworkProcessCounters, UInt64)?
    private var received: UInt64 = 0, sent: UInt64 = 0

    mutating func record(_ snapshot: NetworkProcessCounters, at now: UInt64, limit: Int) throws -> (InterfaceCounters, NetworkProcessList) {
        let old = previous
        previous = (snapshot, now)
        guard let (last, start) = old else {
            return (InterfaceCounters(received: received, sent: sent, bitsPerSecond: 0), limit > 0 ? .collecting : .hidden)
        }
        guard now > start else { throw NetworkReadError.counterDiscontinuity }
        let seconds = Double(now - start) / 1e9
        var rates: [NetworkProcessRate] = []
        var rx = received, tx = sent
        var matched = false
        for (pid, current) in snapshot.entries {
            guard let old = last.entries[pid], old.name == current.name else { continue }
            matched = true
            guard current.received >= old.received, current.sent >= old.sent else { throw NetworkReadError.counterDiscontinuity }
            let down = current.received - old.received, up = current.sent - old.sent
            let (nextRx, overflowRx) = rx.addingReportingOverflow(down)
            let (nextTx, overflowTx) = tx.addingReportingOverflow(up)
            guard !overflowRx, !overflowTx else { throw NetworkReadError.counterDiscontinuity }
            rx = nextRx
            tx = nextTx
            if limit > 0 {
                rates.append(.init(pid: pid, name: current.name, receivedBytesPerSecond: Double(down) / seconds,
                                   sentBytesPerSecond: Double(up) / seconds))
            }
        }
        guard matched else { throw NetworkReadError.awaitingBaseline }
        received = rx
        sent = tx
        if limit > 0 {
            rates.sort {
                let lhs = max($0.receivedBytesPerSecond, $0.sentBytesPerSecond)
                let rhs = max($1.receivedBytesPerSecond, $1.sentBytesPerSecond)
                return lhs == rhs ? $0.pid < $1.pid : lhs > rhs
            }
        }
        return (InterfaceCounters(received: rx, sent: tx, bitsPerSecond: 0),
                limit > 0 ? .measured(Array(rates.prefix(limit))) : .hidden)
    }
}
