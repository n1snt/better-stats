import Foundation

/// Presentation-only choices. Read once on opening or on a preference change, never on a sampling tick.
public struct PopupPreferences: Equatable, Sendable {
    public enum Color: String, CaseIterable, Sendable {
        case accent = "system", blue = "secondBlue", green = "secondGreen", red = "secondRed"
        case orange = "secondOrange", purple = "secondPurple", gray = "secondGray", yellow = "secondYellow"
        case pink, teal, indigo, lightGray, monochrome

        public var title: String {
            switch self {
            case .accent: "System accent"
            case .lightGray: "Light gray"
            default: String(describing: self).capitalized
            }
        }
    }
    public enum Scale: String, CaseIterable, Sendable {
        case none, linear, square, cube, logarithmic, fixed
    }

    public static let historySizes = [60, 120, 180, 300, 600]
    public let metric: Metric
    public let capacity: Int
    public let color, secondaryColor: Color
    public let scale: Scale
    public let fixedPercent: Int
    public enum RateUnit: String, CaseIterable, Sendable {
        case bytes = "byte", KB, MB, GB, TB
        public var label: String { self == .bytes ? "B/s" : rawValue + "/s" }
        var multiplier: Double {
            switch self { case .bytes: 1; case .KB: 1e3; case .MB: 1e6; case .GB: 1e9; case .TB: 1e12 }
        }
    }
    public let fixedRate: Int
    public let rateUnit: RateUnit
    public var fixedMaximum: Double { metric.hasTwoPopupCharts ? Double(fixedRate) * rateUnit.multiplier : Double(fixedPercent) }
    public let breakdownColors: [Color]
    public let remainingColor: Color
    public let reverseOrder, openPinned: Bool

    public init(_ metric: Metric, defaults: UserDefaults = .standard) {
        self.metric = metric
        func key(_ suffix: String) -> String { "\(metric.rawValue)_\(suffix)" }
        func color(_ suffix: String, _ fallback: Color) -> Color {
            defaults.string(forKey: key(suffix)).flatMap(Color.init(rawValue:)) ?? fallback
        }
        capacity = Self.capacity(for: metric, defaults: defaults)
        self.color = color(metric.popupColorKey, metric.hasTwoPopupCharts ? .blue : .accent)
        secondaryColor = metric.hasTwoPopupCharts ? color(metric.popupSecondaryColorKey, .red) : .red
        let storedScale = defaults.string(forKey: key(metric.popupScaleKey)).flatMap(Scale.init(rawValue:)) ?? .none
        scale = metric.hasTwoPopupCharts && storedScale == .none ? .linear : storedScale
        let percent = defaults.integer(forKey: key("lineChartFixedScale"))
        fixedPercent = (1...100).contains(percent) ? percent : 100
        let rate = defaults.integer(forKey: key("chartFixedScale"))
        fixedRate = rate > 0 ? rate : 12
        rateUnit = defaults.string(forKey: key("chartFixedScaleSize")).flatMap(RateUnit.init(rawValue:)) ?? .MB
        breakdownColors = metric.popupSegments.map { color($0.key, $0.color) }
        remainingColor = metric == .cpu || metric == .ram ? color(metric == .cpu ? "idleColor" : "freeColor", .lightGray) : .lightGray
        reverseOrder = metric.hasTwoPopupCharts && defaults.bool(forKey: key("reverseOrder"))
        openPinned = defaults.bool(forKey: key("popup_openPinned"))
    }

    /// The history owner should resize its existing buffer, retaining the newest samples.
    public static func capacity(for metric: Metric, defaults: UserDefaults = .standard) -> Int {
        let count = defaults.integer(forKey: "\(metric.rawValue)_\(metric.popupHistoryKey)")
        return count > 0 ? min(1024, count) : (metric == .sensors ? 120 : 180)
    }
}

public extension Metric {
    var hasPopupChart: Bool { self != .clock && self != .bluetooth }
    var hasTwoPopupCharts: Bool { self == .disk || self == .network }
    var popupHistoryKey: String { hasTwoPopupCharts ? "chartHistory" : "lineChartHistory" }
    var popupScaleKey: String { hasTwoPopupCharts ? "chartScale" : "lineChartScale" }
    var popupColorKey: String {
        switch self { case .disk: "readColor"; case .network: "downloadColor"; default: "chartColor" }
    }
    var popupSecondaryColorKey: String { self == .disk ? "writeColor" : "uploadColor" }
    var popupSegments: [(key: String, title: String, color: PopupPreferences.Color)] {
        switch self {
        case .cpu: [("systemColor", "System", .red), ("userColor", "User", .blue)]
        case .ram: [("appColor", "App", .blue), ("wiredColor", "Wired", .orange), ("compressedColor", "Compressed", .pink)]
        default: []
        }
    }
}
