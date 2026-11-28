import Foundation

public struct NetworkSample: Sendable {
    public let interfaceName: String
    public let receivedBytesPerSecond: Double
    public let sentBytesPerSecond: Double
    /// Sum of measured intervals, not the kernel's lifetime counters.
    public let totalReceivedBytes: UInt64
    public let totalSentBytes: UInt64
    let elapsed: TimeInterval
}

public enum NetworkReadError: Error, Equatable {
    case configurationUnavailable
    case interfaceUnavailable
    case systemError(Int32)
    case awaitingBaseline
    case counterDiscontinuity
}

struct InterfaceCounters {
    let received: UInt64
    let sent: UInt64
    let bitsPerSecond: UInt64
}

struct NetworkAccumulator {
    private var previous: (InterfaceCounters, UInt64)?
    private(set) var totals: NetworkTotals

    init(totals: NetworkTotals = .zero) {
        self.totals = totals
    }

    mutating func invalidate() { previous = nil }

    mutating func record(_ counters: InterfaceCounters, on name: String, at time: UInt64) throws -> NetworkSample {
        let last = previous
        previous = (counters, time)
        guard let (old, start) = last else { throw NetworkReadError.awaitingBaseline }
        guard time > start, counters.received >= old.received, counters.sent >= old.sent else {
            throw NetworkReadError.counterDiscontinuity
        }
        let elapsed = Double(time - start) / 1e9
        let received = counters.received - old.received
        let sent = counters.sent - old.sent
        let rx = Double(received) / elapsed
        let tx = Double(sent) / elapsed
        // Stats allows 50% headroom, or 100 Gbit/s when the driver reports no speed.
        let limit = counters.bitsPerSecond == 0 ? 12_500_000_000 : Double(counters.bitsPerSecond) / 8 * 1.5
        let (newReceived, rxOverflow) = totals.received.addingReportingOverflow(received)
        let (newSent, txOverflow) = totals.sent.addingReportingOverflow(sent)
        guard rx <= limit, tx <= limit, !rxOverflow, !txOverflow else {
            throw NetworkReadError.counterDiscontinuity
        }
        totals = NetworkTotals(received: newReceived, sent: newSent)
        return NetworkSample(interfaceName: name, receivedBytesPerSecond: rx, sentBytesPerSecond: tx,
                             totalReceivedBytes: newReceived, totalSentBytes: newSent, elapsed: elapsed)
    }
}
