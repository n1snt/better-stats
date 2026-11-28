import AppKit

/// Use the same Stats color keys as the popup breakdown, not separate widget copies.
struct WidgetChartPalette: Equatable {
    var segments: [NSColor] = []
    var clusters: [WidgetCPUCluster: NSColor] = [:]
    var remaining = NSColor.secondaryLabelColor.withAlphaComponent(0.35)

    @MainActor init(module: WidgetModule, style: MenuBarStyle, defaults: UserDefaults) {
        guard [.barChart, .pieChart, .tachometer].contains(style) else { return }
        func ink(_ key: String, _ fallback: NSColor) -> NSColor {
            guard let raw = defaults.string(forKey: key) else { return fallback }
            switch raw {
            case "system", "systemAccent": return .controlAccentColor
            case "lightGray": return .lightGray
            default:
                let raw = raw.hasPrefix("second") ? raw.dropFirst(6).lowercased() : raw
                guard let color = WidgetColor(rawValue: raw), ![.utilization, .pressure, .automatic].contains(color) else { return fallback }
                return color.foreground(for: .text, usage: nil, pressure: nil)
            }
        }
        switch module {
        case .cpu:
            segments = [ink("CPU_systemColor", .systemRed), ink("CPU_userColor", .systemBlue)]
            remaining = ink("CPU_idleColor", remaining)
            if style == .barChart {
                clusters = [.efficiency: ink(WidgetCPUCluster.efficiency.colorKey, .systemTeal),
                            .performance: ink(WidgetCPUCluster.performance.colorKey, .systemIndigo),
                            .super: ink(WidgetCPUCluster.super.colorKey, .systemOrange)]
            }
        case .ram:
            segments = [ink("RAM_appColor", .systemBlue), ink("RAM_wiredColor", .systemOrange), ink("RAM_compressedColor", .systemPink)]
            remaining = ink("RAM_freeColor", remaining)
        default: segments = [.systemBlue]
        }
    }

    init() {}
}
