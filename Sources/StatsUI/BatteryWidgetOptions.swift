import Foundation

public struct BatteryWidgetOptions: Equatable, Sendable {
    public enum Info: String, CaseIterable, Sendable {
        case none, innerPercentage, percentage, time, percentageAndTime, timeAndPercentage
        public var title: String {
            switch self {
            case .none: "None"
            case .innerPercentage: "Percentage inside the icon"
            case .percentage: "Percentage"
            case .time: "Time"
            case .percentageAndTime: "Percentage and time"
            case .timeAndPercentage: "Time and percentage"
            }
        }
        public static let details: [Self] = [.percentage, .time, .percentageAndTime, .timeAndPercentage]
    }
    public enum Key: String, Sendable {
        case additional = "Battery_battery_additional", mode = "Battery_battery_details_mode"
        case hideWhenFull = "Battery_battery_hideAdditionalWhenFull", color = "Battery_battery_color"
        case xl = "Battery_battery_xlSize", chargerInside = "Battery_battery_chargerInside"
    }
    let info: Info
    let shortTime, hideWhenFull, colorize, xl, chargerInside: Bool

    public static func legacyInfo(_ style: MenuBarStyle, in defaults: UserDefaults) -> Info {
        let legacy: WidgetOption = style == .battery ? .showPercentage : .showDetails
        let enabled = defaults.bool(forKey: legacy.key(for: .battery, style: style))
        return style == .battery ? (enabled ? .percentage : .none) : (enabled ? .percentageAndTime : .percentage)
    }

    init?(_ style: MenuBarStyle, in defaults: UserDefaults) {
        guard style == .battery || style == .batteryDetails else { return nil }
        let icon = style == .battery
        let key: Key = icon ? .additional : .mode
        if let raw = defaults.object(forKey: key.rawValue) as? String, let info = Info(rawValue: raw),
           icon || Info.details.contains(info) { self.info = info }
        else { info = Self.legacyInfo(style, in: defaults) }
        func flag(_ key: Key, _ initial: Bool) -> Bool {
            guard icon, let n = defaults.object(forKey: key.rawValue) as? NSNumber,
                  CFGetTypeID(n) == CFBooleanGetTypeID() else { return initial }
            return n.boolValue
        }
        shortTime = defaults.string(forKey: "Battery_timeFormat") != "long"
        hideWhenFull = flag(.hideWhenFull, true)
        colorize = flag(.color, false)
        xl = flag(.xl, false)
        chargerInside = flag(.chargerInside, true)
    }
}
