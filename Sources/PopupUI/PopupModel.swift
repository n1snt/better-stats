/// A presentation snapshot. The sampling layer owns history; opening a popup never takes a sample.
public struct PopupModel: Equatable, Sendable {
    public let sections: [PopupSection]
    public let summary: PopupSummary?

    public init(sections: [PopupSection], summary: PopupSummary? = nil) {
        self.sections = sections
        self.summary = summary
    }
}

public struct PopupSection: Equatable, Sendable {
    public let title: String
    public let rows: [PopupRow]
    public let chart: PopupChart?
    struct Loading: Equatable, Sendable {
        let message: String
        let reservedRows: Int
    }
    private(set) var loadingState: Loading?
    public var isLoading: Bool { loadingState != nil }

    public init(title: String, rows: [PopupRow] = [], chart: PopupChart? = nil) {
        self.title = title
        self.rows = rows
        self.chart = chart
    }

    /// Supply a localized status message, not a placeholder measurement.
    public static func loading(title: String, message: String, reservingRows: Int = 1) -> Self {
        var section = Self(title: title)
        section.loadingState = Loading(message: message, reservedRows: max(1, reservingRows))
        return section
    }
}

public struct PopupRow: Equatable, Sendable {
    public let label: String
    public let value: String?
    public let processID: Int32?

    public init(_ label: String, _ value: String?, processID: Int32? = nil) {
        self.label = label
        self.value = value
        self.processID = processID
    }
}

public struct PopupChart: Equatable, Sendable {
    public let samples: [Double?]
    public let capacity: Int
    public let unit: String

    var plotRange: ClosedRange<Double>? {
        if unit == "%" { return 0...100 }
        let values = samples.compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return nil }
        return min(0, low)...max(0, high)
    }

    /// Samples are ordered oldest to newest. Nil and non-finite readings leave a gap.
    public init(samples: [Double?], capacity: Int = 180, unit: String = "") {
        self.capacity = min(1024, max(1, capacity))
        self.samples = samples.suffix(self.capacity).map { $0.flatMap { $0.isFinite ? $0 : nil } }
        self.unit = unit
    }
}
