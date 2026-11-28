import Foundation

/// Captured when settings change. Never enumerate defaults on a sampling tick.
public struct SensorModulePreferences: Equatable, Sendable {
    public static let stackOrderKey = "Sensors_stackOrder"
    public let includeUnknown: Bool
    public let includeHID: Bool
    public let fanPercentage: Bool
    public private(set) var stack: [String]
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
        var selected = Set<String>()
        for (key, raw) in defaults.dictionaryRepresentation() where key.hasPrefix("sensor_") {
            guard let (id, role) = Self.preference(key), let n = raw as? NSNumber,
                  CFGetTypeID(n) == CFBooleanGetTypeID() else { continue }
            switch role {
            case .stack where n.boolValue: selected.insert(id)
            case .popup where !n.boolValue: hidden.insert(id)
            case .chart where n.boolValue: charts.insert(id)
            default: break
            }
        }
        let saved = Self.decodeOrder(defaults.object(forKey: Self.stackOrderKey)) ?? []
        stack = saved.filter { selected.remove($0) != nil } + selected.sorted()
    }

    public static func decodeOrder(_ raw: Any?) -> [String]? {
        guard let ids = raw as? [String], ids.count <= 65536, Set(ids).count == ids.count,
              ids.allSatisfy({ preference(Role.stack.key($0))?.1 == .stack }) else { return nil }
        return ids
    }

    public static func setStackEnabled(_ enabled: Bool, id: String, defaults: UserDefaults = .standard) {
        let key = Role.stack.key(id)
        guard preference(key)?.1 == .stack else { return }
        if !enabled, let order = decodeOrder(defaults.object(forKey: stackOrderKey)), order.contains(id) {
            defaults.set(order.filter { $0 != id }, forKey: stackOrderKey)
        }
        defaults.set(enabled, forKey: key)
    }

    @discardableResult
    public static func moveStackSensor(_ id: String, by step: Int, defaults: UserDefaults = .standard) -> Bool {
        var order = Self(defaults).stack
        guard step == -1 || step == 1, let index = order.firstIndex(of: id), order.indices.contains(index + step) else { return false }
        order.swapAt(index, index + step)
        defaults.set(order, forKey: stackOrderKey)
        return true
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
