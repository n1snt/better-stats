import Foundation

/// Menu charts use sample counts rather than popup durations.
public struct ChartWidgetOptions: Equatable, Sendable {
    public enum Key: String, Sendable {
        case historyCount, scale, uploadColor, downloadColor

        public func key(_ module: WidgetModule, _ style: MenuBarStyle) -> String {
            "\(module.rawValue)_\(style.rawValue)_\(rawValue)"
        }
    }
    public enum Scale: String, CaseIterable, Sendable {
        case none, linear, square, cube, logarithmic

        func fraction(_ value: Double, peak: Double, floor: Double) -> Double {
            guard value > 0, peak > 0 else { return 0 }
            switch self {
            case .none: return value <= 1 ? value : value / peak
            case .linear: return value / peak
            case .square: return sqrt(value / peak)
            case .cube: return cbrt(value / peak)
            case .logarithmic:
                guard value > floor else { return 0 }
                return log(value / floor) / log(peak / floor)
            }
        }
    }

    public static let counts = [30, 60, 90, 120]
    public static let directionColors = WidgetColor.allCases.filter { ![.utilization, .pressure].contains($0) }
    public let count: Int
    public let scale: Scale
    public let uploadColor, downloadColor: WidgetColor

    init?(module: WidgetModule, style: MenuBarStyle, defaults: UserDefaults) {
        guard style == .lineChart || style == .networkChart else { return nil }
        let count = defaults.integer(forKey: Key.historyCount.key(module, style))
        self.count = Self.counts.contains(count) ? count : 60
        scale = defaults.string(forKey: Key.scale.key(module, style)).flatMap(Scale.init(rawValue:))
            ?? (style == .lineChart ? .none : .linear)
        func color(_ key: Key) -> WidgetColor {
            guard style == .networkChart, let raw = defaults.string(forKey: key.key(module, style)),
                  let color = WidgetColor(rawValue: raw), Self.directionColors.contains(color) else { return .automatic }
            return color
        }
        uploadColor = color(.uploadColor)
        downloadColor = color(.downloadColor)
    }
}
