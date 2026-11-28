import Foundation

/// Captured when settings change. Never enumerate defaults on a sampling tick.
public struct SensorModulePreferences: Equatable, Sendable {
    public let includeUnknown: Bool
    public let includeHID: Bool
    public let fanPercentage: Bool
    public private(set) var stack: Set<String> = []
    public private(set) var hidden: Set<String> = []
    public private(set) var charts: Set<String> = []

    public mutating func limitStackReads(stackVisible: Bool, fanBarVisible: Bool) {
        guard !stackVisible else { return }
        stack = fanBarVisible ? stack.filter { id in
            id.utf8.count == 4 && id.hasPrefix("F") && id.hasSuffix("Ac") &&
                id.utf8.dropFirst().first.map { (48...57).contains($0) } == true
        } : []
    }

    public init(_ defaults: UserDefaults = .standard) {
        includeUnknown = defaults.bool(forKey: "Sensors_unknown")
        includeHID = defaults.bool(forKey: "Sensors_hid")
        fanPercentage = defaults.string(forKey: "Sensors_fanValue") != "rpm"
        for (key, raw) in defaults.dictionaryRepresentation() where key.hasPrefix("sensor_") {
            guard let (id, role) = Self.preference(key), let n = raw as? NSNumber,
                  CFGetTypeID(n) == CFBooleanGetTypeID() else { continue }
            switch role {
            case .stack where n.boolValue: stack.insert(id)
            case .popup where !n.boolValue: hidden.insert(id)
            case .chart where n.boolValue: charts.insert(id)
            default: break
            }
        }
    }

    public enum Role: String, Sendable {
        case stack = "", popup = "_popup", chart = "_chart"

        public func key(_ id: String) -> String { "sensor_" + id + rawValue }
    }

    public static func preference(_ key: String) -> (String, Role)? {
        guard key.hasPrefix("sensor_"), !key.hasSuffix("_notification") else { return nil }
        let role: Role = key.hasSuffix("_popup") ? .popup : key.hasSuffix("_chart") ? .chart : .stack
        let id = String(key.dropFirst(7).dropLast(role.rawValue.count))
        guard (1...128).contains(id.utf8.count), id.utf8.allSatisfy({ (32...126).contains($0) }),
              !id.hasSuffix("_popup"), !id.hasSuffix("_chart"), !id.hasSuffix("_notification") else { return nil }
        return (id, role)
    }
}
