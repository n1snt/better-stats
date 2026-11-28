import PopupUI

/// The selected volume already has continuous charts. Keep other volumes' charts only while requested.
struct DiskVolumeHistories {
    private struct Trace {
        let driver: UInt64
        var samples: PopupHistory
    }
    private var traces: [String: Trace] = [:]
    mutating func keep(_ ids: Set<String>) {
        if !traces.isEmpty { traces = traces.filter { ids.contains($0.key) } }
    }

    mutating func sections(id: String, name: String, driver: UInt64, read: Double?, write: Double?,
                           showRead: Bool, showWrite: Bool, capacity: Int) -> [PopupSection] {
        guard showRead || showWrite else { traces.removeValue(forKey: id); return [] }
        if traces[id]?.driver != driver { traces[id] = Trace(driver: driver, samples: .init(capacity: capacity)) }
        traces[id]?.samples.resize(to: capacity)
        traces[id]?.samples.append(showRead ? read : nil, showWrite ? write : nil)
        guard let trace = traces[id] else { return [] }
        var result: [PopupSection] = []
        if showRead { result.append(.init(title: "\(name) read history", chart: trace.samples.chart(unit: " B/s"), visibilityTitle: "Per-volume read history")) }
        if showWrite { result.append(.init(title: "\(name) write history", chart: trace.samples.chart(unit: " B/s", second: true), visibilityTitle: "Per-volume write history")) }
        return result
    }
}
