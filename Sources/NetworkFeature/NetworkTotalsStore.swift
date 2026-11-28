import Foundation
import HistoryFeature
import OSLog

struct NetworkTotals: Codable, Equatable, Sendable {
    let received, sent: UInt64
    static let zero = Self(received: 0, sent: 0)
}

/// Only the accumulated bytes survive a restart, never interface counters or timestamps.
struct NetworkTotalsStore {
    private var cache: LastReadingCache<NetworkTotals>?
    private var accumulator: NetworkAccumulator

    init(file: URL?) throws {
        cache = file.map { LastReadingCache(file: $0) }
        accumulator = NetworkAccumulator(totals: try cache?.restore()?.value ?? .zero)
    }

    mutating func invalidate() { accumulator.invalidate() }

    mutating func record(_ counters: InterfaceCounters, on interface: String?, at time: UInt64) throws -> NetworkSample {
        let previous = accumulator.totals
        let sample = try accumulator.record(counters, on: interface, at: time)
        if cache != nil, accumulator.totals != previous || cache?.hasPendingValue == true {
            do {
                try cache?.record(accumulator.totals, interval: sample.elapsed)
            } catch {
                // A full disk doesn't invalidate a measured rate. Keep the pending total for retry.
                Logger(subsystem: "BetterStats", category: "NetworkTotals").error("Could not save totals: \(error)")
            }
        }
        return sample
    }

    mutating func flush() throws { try cache?.flush() }

    mutating func reset() throws {
        // Commit the reset before discarding the in-memory totals.
        var replacement = cache
        try replacement?.record(.zero, interval: 1)
        try replacement?.flush()
        cache = replacement
        accumulator = NetworkAccumulator()
    }
}
