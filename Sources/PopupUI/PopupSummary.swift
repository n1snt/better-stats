import MonitoringCore

public struct PopupSummary: Equatable, Sendable {
    public typealias Color = PopupPreferences.Color

    public struct Segment: Equatable, Sendable {
        public let fraction: Double
        public let color: Color

        public init(_ fraction: Double, _ color: Color) {
            self.fraction = fraction
            self.color = color
        }
    }

    public struct Detail: Equatable, Sendable {
        public let symbol: String
        public let label: String
        public let value: String?

        public init(_ symbol: String, _ label: String, _ value: String?) {
            self.symbol = symbol
            self.label = label
            self.value = value
        }
    }

    public let title: String
    public let usage: Double?
    public internal(set) var segments: [Segment]
    var remainingColor: Color = .lightGray
    public let details: [Detail]

    /// All fractions describe a share of the whole, not a percentage of used capacity.
    public init(title: String, usage: Double?, segments: [Segment], details: [Detail]) {
        self.title = title
        self.usage = usage.flatMap { (0...1).contains($0) ? $0 : nil }
        // A bad component invalidates the breakdown, not the independent total.
        self.segments = self.usage != nil && segments.allSatisfy { (0...1).contains($0.fraction) }
            && segments.reduce(0, { $0 + $1.fraction }) <= 1 + 4 * Double.ulpOfOne ? segments : []
        self.details = details
    }
}
