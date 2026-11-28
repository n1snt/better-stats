import Foundation
import MonitoringCore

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
    /// Stable preference name for sections whose heading is a sensor, device or calendar month.
    public let visibilityTitle: String
    public let rows: [PopupRow]
    public internal(set) var chart: PopupChart?
    public private(set) var month: ClockMonth?
    public private(set) var clocks: [PopupClock] = []
    struct Loading: Equatable, Sendable {
        let message: String
        let reservedRows: Int
    }
    private(set) var loadingState: Loading?
    public var isLoading: Bool { loadingState != nil }

    public init(title: String, rows: [PopupRow] = [], chart: PopupChart? = nil, visibilityTitle: String? = nil) {
        self.title = title
        self.visibilityTitle = visibilityTitle ?? title
        self.rows = rows
        self.chart = chart
    }

    public init(month: ClockMonth) {
        self.init(title: "Calendar", visibilityTitle: "Calendar")
        self.month = month
    }

    public init(clocks: [PopupClock]) {
        self.init(title: "Clocks")
        self.clocks = clocks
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
    public let processStart: ProcessStart?
    public let legendColor: PopupSummary.Color?

    public init(_ label: String, _ value: String?, processID: Int32? = nil,
                processStart: ProcessStart? = nil, legendColor: PopupSummary.Color? = nil) {
        self.label = label
        self.value = value
        self.processID = processID
        self.processStart = processStart
        self.legendColor = legendColor
    }
}

public struct PopupChart: Equatable, Sendable {
    public private(set) var samples: [Double?]
    public private(set) var capacity: Int
    public let unit: String
    public let secondary: Bool
    private(set) var color = PopupPreferences.Color.accent
    private(set) var scale = PopupPreferences.Scale.none
    private var fixedMaximum = 100.0

    var plotRange: ClosedRange<Double>? {
        if scale == .fixed { return 0...fixedMaximum }
        if scale == .none && unit == "%" { return 0...100 }
        var low = Double.infinity, high = -Double.infinity
        for case let value? in samples {
            low = min(low, value)
            high = max(high, value)
        }
        return low.isFinite ? min(0, low)...max(0, high) : nil
    }

    /// Samples are ordered oldest to newest. Nil and non-finite readings leave a gap.
    public init(samples: [Double?], capacity: Int = 180, unit: String = "", secondary: Bool = false) {
        self.capacity = min(1024, max(1, capacity))
        self.samples = samples.suffix(self.capacity).map {
            guard let value = $0, value.isFinite else { return nil }
            if unit == "%", !(0...100).contains(value) { return nil }
            if (unit == " B/s" || unit == " b/s"), value < 0 { return nil }
            return value
        }
        self.unit = unit
        self.secondary = secondary
    }

    mutating func apply(_ prefs: PopupPreferences) {
        capacity = prefs.capacity
        if samples.count > capacity { samples = Array(samples.suffix(capacity)) }
        color = secondary ? prefs.secondaryColor : prefs.color
        scale = unit == " MiB" || unit == " ms" || prefs.metric == .sensors ? .none : prefs.scale
        // The scale preference is a byte rate even when network samples are rendered as bits.
        fixedMaximum = prefs.fixedMaximum * (unit == " b/s" ? 8 : 1)
    }

    func heightFraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        // Normalize first so opposite finite extremes do not overflow the span.
        let maximum = max(abs(range.lowerBound), abs(range.upperBound))
        guard maximum > 0 else { return 0 }
        let bottom = range.lowerBound / maximum
        let clipped = min(range.upperBound, max(range.lowerBound, value))
        let fraction = (clipped / maximum - bottom) / (range.upperBound / maximum - bottom)
        switch scale {
        case .square: return fraction.squareRoot()
        case .cube: return cbrt(fraction)
        case .logarithmic:
            // Stats' log baseline is 1% for utilization and 256 B/s for bandwidth.
            let baseline = unit == "%" ? 1.0 : (unit == " b/s" ? 2_048 : 256)
            guard clipped > baseline, maximum > baseline else { return 0 }
            return log(clipped / baseline) / log(maximum / baseline)
        default: return fraction
        }
    }
}
