import AppKit

public enum WidgetColor: String, CaseIterable, Sendable {
    case automatic, monochrome, accent, utilization, pressure
    case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown, gray

    public static func options(for module: WidgetModule) -> [WidgetColor] {
        allCases.filter {
            switch $0 {
            case .utilization: module == .cpu || module == .ram
            case .pressure: module == .ram
            default: true
            }
        }
    }

    public var title: String {
        switch self {
        case .accent: "System accent"
        case .utilization: "Based on utilization"
        case .pressure: "Based on pressure"
        default: rawValue.capitalized
        }
    }

    public static func saved(for module: WidgetModule, in defaults: UserDefaults = .standard) -> WidgetColor {
        guard let raw = defaults.string(forKey: "\(module.rawValue)_widgetColor"),
              let color = Self(rawValue: raw), options(for: module).contains(color) else { return .automatic }
        return color
    }

    public func save(for module: WidgetModule, in defaults: UserDefaults = .standard) {
        guard Self.options(for: module).contains(self) else { return }
        defaults.set(rawValue, forKey: "\(module.rawValue)_widgetColor")
    }

    @MainActor func foreground(for style: MenuBarStyle, usage: Double?, pressure: WidgetPressure?) -> NSColor {
        // Stats' boxed chart uses the inverse monochrome color for its trace.
        let neutral: NSColor = style == .lineChart ? .textBackgroundColor : .labelColor
        switch self {
        case .automatic: return style == .lineChart ? .controlAccentColor : neutral
        case .monochrome: return neutral
        case .accent: return .controlAccentColor
        case .utilization:
            guard let usage, (0...1).contains(usage) else { return .labelColor }
            switch usage {
            case ...0.6: return UtilizationPalette.low
            case ...0.8: return UtilizationPalette.medium
            default: return UtilizationPalette.high
            }
        case .pressure:
            guard let usage, (0...1).contains(usage) else { return neutral }
            switch pressure {
            case .normal: return .systemGreen
            case .warning: return .systemOrange
            case .critical: return .systemRed
            case nil: return neutral
            }
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .teal: return .systemTeal
        case .cyan: return .systemCyan
        case .blue: return .systemBlue
        case .indigo: return .systemIndigo
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .brown: return .systemBrown
        case .gray: return .systemGray
        }
    }
}
