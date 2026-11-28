/// The user's locked slots are local to the open popup, never part of the sampler.
struct PopupProcessRanking {
    private var locks: [Int: PopupRow] = [:]
    func locked(_ index: Int) -> Bool { locks[index] != nil }

    mutating func toggle(_ index: Int, row: PopupRow) {
        guard row.processID != nil, row.processStart != nil else { return }
        if locks.removeValue(forKey: index) == nil { locks[index] = row }
    }

    mutating func display(_ rows: [PopupRow]) -> [PopupRow] {
        guard !locks.isEmpty else { return rows }
        guard rows.contains(where: { $0.processStart != nil }) else { locks.removeAll(); return rows }
        locks = locks.filter { rows.indices.contains($0.key) }
        func same(_ a: PopupRow, _ b: PopupRow) -> Bool {
            a.processID == b.processID && a.processStart == b.processStart
        }
        var rest = rows, display = rows
        for (index, locked) in locks {
            if let current = rest.firstIndex(where: { same($0, locked) }) {
                display[index] = rest.remove(at: current)
            } else {
                // A process leaving the ranking is not a measurement of zero or its old percentage.
                display[index] = PopupRow(locked.label, nil, processID: locked.processID, processStart: locked.processStart)
            }
        }
        for (index, row) in zip(rows.indices.filter { locks[$0] == nil }, rest) { display[index] = row }
        return display
    }
}
