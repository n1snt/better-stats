import Foundation

/// Each option belongs to one module/style pair. Read only when applying preferences.
public enum WidgetOption: String, Sendable {
    case label, box, units, symbols, reverseOrder, singleRow, showPercentage, showDetails, perCore, splitValue, animation
    case clusters, hyperthreads
    case frame, gradientFill, value, valueColor

    public var title: String {
        switch self {
        case .label: "Show label"
        case .box: "Chart background"
        case .units: "Show units"
        case .symbols: "Show row labels"
        case .reverseOrder: "Reverse order"
        case .singleRow: "Single row"
        case .showPercentage: "Show percentage"
        case .showDetails: "Show details"
        case .perCore: "Show individual cores"
        case .splitValue: "Show usage breakdown"
        case .animation: "Animate fan when running"
        case .clusters: "Group by core cluster"
        case .hyperthreads: "Show logical threads"
        case .frame: "Chart frame"
        case .gradientFill: "Gradient fill"
        case .value: "Show value"
        case .valueColor: "Colorize value"
        }
    }

    public static func options(for module: WidgetModule, style: MenuBarStyle) -> [Self] {
        switch style {
        case .mini, .pieChart, .tachometer: [.label]
        case .lineChart: [.label, .value, .valueColor, .gradientFill, .box, .frame]
        case .barChart:
            switch module {
            case .cpu: [.box, .label, .perCore, .hyperthreads, .clusters, .splitValue]
            case .ram: [.box, .label, .splitValue]
            default: [.box, .label]
            }
        case .networkChart: [.label, .reverseOrder, .gradientFill, .box, .frame]
        case .speed: [.units, .reverseOrder]
        case .memory: [.symbols, .reverseOrder]
        case .stack: [.singleRow]
        case .battery: [.showPercentage]
        case .batteryDetails: [.showDetails]
        case .icon: module == .sensors ? [.animation] : []
        case .label, .state, .text: []
        }
    }

    public func key(for module: WidgetModule, style: MenuBarStyle) -> String {
        switch self {
        case .perCore: "CPU_usagePerCore"
        case .hyperthreads: "CPU_hyperhreading"
        case .clusters: "CPU_clustersGroup"
        case .splitValue: "\(module.rawValue)_splitValue"
        default: "\(module.rawValue)_\(style.rawValue)_\(rawValue)"
        }
    }

    public func initialValue(for module: WidgetModule, style: MenuBarStyle) -> Bool {
        switch self {
        case .label: style == .mini && module != .battery
        case .box: style != .networkChart
        case .symbols, .units, .gradientFill: true
        default: false
        }
    }

    static func enabled(for module: WidgetModule, style: MenuBarStyle, in defaults: UserDefaults) -> Set<Self> {
        Set(options(for: module, style: style).filter {
            defaults.object(forKey: $0.key(for: module, style: style)) as? Bool
                ?? $0.initialValue(for: module, style: style)
        })
    }
}
