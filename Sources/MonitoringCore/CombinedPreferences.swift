import CoreFoundation
import Foundation

public struct CombinedPreferences: Equatable, Sendable {
    public static let defaultSpacing = 4
    public enum Key {
        public static let summary = "CombinedModules_popup", separator = "CombinedModules_separator"
        public static let spacing = "CombinedModules_spacing", modifier = "CombinedModules_modifier", order = "CombinedModules_order"
    }
    public enum Modifier: String, CaseIterable, Sendable {
        case off, option, shift, optionShift

        public var title: String {
            switch self {
            case .off: "Off"
            case .option: "Option"
            case .shift: "Shift"
            case .optionShift: "Option + Shift"
            }
        }
    }
    public static let changed = Notification.Name("BetterStats.CombinedPreferencesChanged")
    public let summary: Bool
    public let separator: Bool
    public let spacing: Int
    public let modifier: Modifier
    private let order: [Metric]

    public init(_ defaults: UserDefaults = .standard) {
        summary = defaults.object(forKey: Key.summary) as? Bool ?? true
        separator = defaults.bool(forKey: Key.separator)
        let space = defaults.object(forKey: Key.spacing) as? Int ?? Self.defaultSpacing
        spacing = (0...8).contains(space) ? space : Self.defaultSpacing
        modifier = defaults.string(forKey: Key.modifier).flatMap(Modifier.init) ?? (summary ? .option : .off)
        order = (defaults.stringArray(forKey: Key.order) ?? []).compactMap(Metric.init)
    }

    public func ordered(_ modules: [Metric]) -> [Metric] {
        var seen = Set<Metric>()
        return (order + modules).filter { modules.contains($0) && seen.insert($0).inserted }
    }

    public static func validates(key: String, value: Any) -> Bool? {
        switch key {
        case Key.summary, Key.separator:
            return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true
        case Key.spacing:
            guard let n = value as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(), !CFNumberIsFloatType(n) else { return false }
            return n.compare(0) != .orderedAscending && n.compare(8) != .orderedDescending
        case Key.modifier: return (value as? String).flatMap(Modifier.init) != nil
        case Key.order:
            guard let ids = value as? [String], ids.count <= Metric.allCases.count else { return false }
            return ids.allSatisfy { Metric(rawValue: $0) != nil } && Set(ids).count == ids.count
        default: return nil
        }
    }
}
