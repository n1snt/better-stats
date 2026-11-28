/// A presentation snapshot. The sampling layer owns history; opening a popup never takes a sample.
public struct PopupModel: Equatable, Sendable {
    public let sections: [PopupSection]

    public init(sections: [PopupSection]) {
        self.sections = sections
    }
}

public struct PopupSection: Equatable, Sendable {
    public let title: String
    public let rows: [PopupRow]
    public let chart: PopupChart?

    public init(title: String, rows: [PopupRow] = [], chart: PopupChart? = nil) {
        self.title = title
        self.rows = rows
        self.chart = chart
    }
}

public struct PopupRow: Equatable, Sendable {
    public let label: String
    public let value: String?

    public init(_ label: String, _ value: String?) {
        self.label = label
        self.value = value
    }
}

public struct PopupChart: Equatable, Sendable {
    public let samples: [Double?]
    public let capacity: Int
    public let unit: String

    /// Samples are ordered oldest to newest. Nil and non-finite readings leave a gap.
    public init(samples: [Double?], capacity: Int = 180, unit: String = "") {
        self.capacity = min(1024, max(1, capacity))
        self.samples = samples.suffix(self.capacity).map { $0.flatMap { $0.isFinite ? $0 : nil } }
        self.unit = unit
    }
}
