import Foundation

extension AlertMetric {
    private var singleValue: Bool {
        switch self {
        case .temperature, .fan, .batteryLow, .batteryHigh, .bluetoothBattery: true
        default: false
        }
    }

    private var legacyKey: String? {
        switch self {
        case .ramUsed: "RAM_notifications_totalUsage"
        case .diskUsed: "Disk_notificationLevel"
        case .batteryLow: "Battery_lowLevelNotification"
        case .batteryHigh: "Battery_highLevelNotification"
        case .cpuTotal, .cpuSystem, .cpuUser, .efficiency, .performance, .superCores, .ramFree, .ramPressure, .gpuUsage: key
        default: nil
        }
    }

    private var valueKey: String { key + (self == .networkConnection ? "_threshold" : "_value") }
    private var hasValueKey: Bool {
        !singleValue && self != .networkInterface && self != .networkLocalIP && self != .networkPublicIP && self != .networkWiFi
    }

    private func decodeString(_ raw: Any?) -> Int? {
        guard let text = raw as? String else { return nil }
        if self == .ramPressure { return ["warning": 2, "critical": 4][text] }
        guard let value = Double(text), value.isFinite else { return nil }
        if let level = allowedLevels.first(where: { value == (isTemperature ? Double($0) : Double($0) / 100) }) {
            return level
        }
        switch self {
        case .cpuTotal, .cpuSystem, .cpuUser, .efficiency, .performance, .superCores, .ramUsed, .ramFree:
            // Earlier versions accepted arbitrary fractions and displayed the whole percent.
            guard (0.01...1).contains(value) else { return nil }
            return Int(value * 100)
        default: return nil
        }
    }

    func load(from defaults: UserDefaults) -> AlertSetting {
        if self == .ramSwap {
            let rawUnit = defaults.object(forKey: key + "_unit")
            let rawLevel = defaults.object(forKey: valueKey)
            let unit = rawUnit == nil ? .GB : (rawUnit as? String).flatMap(SwapSizeUnit.init(rawValue:))
            let level = rawLevel == nil ? defaultLevel : Self.whole(rawLevel)
            guard let unit, let level, SwapSizeUnit.levels.contains(level) else {
                return .init(enabled: false, level: defaultLevel, swapUnit: .GB)
            }
            let state = defaults.object(forKey: key + "_state")
            // Stats migrated the old swap-size selector to an enabled switch with a default of 1 GB.
            let legacy = (defaults.object(forKey: key) as? String).map(Self.legacySwapSizes.contains) == true
            let enabled = state == nil ? legacy : (state as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } == true
            return .init(enabled: enabled, level: level, swapUnit: unit)
        }
        let off = AlertSetting(enabled: false, level: defaultLevel)
        if singleValue || (defaults.object(forKey: key + "_state") == nil && defaults.object(forKey: valueKey) == nil) {
            var raw = (singleValue ? defaults.object(forKey: key) : nil) ?? legacyKey.flatMap(defaults.object(forKey:))
            if raw == nil, case .bluetoothBattery(let id) = self {
                // Old paired-device identifiers can be uppercase or colon-separated.
                for alias in [id.uppercased(), id.replacingOccurrences(of: "-", with: ":"),
                              id.uppercased().replacingOccurrences(of: "-", with: ":")] {
                    if let found = defaults.object(forKey: Self.bluetoothBattery(alias).key) { raw = found; break }
                }
            }
            return decodeString(raw).map { .init(enabled: true, level: $0) } ?? off
        }
        let raw = defaults.object(forKey: valueKey)
        let level = raw == nil ? defaultLevel : (self == .ramPressure ? decodeString(raw) : Self.whole(raw))
        guard let level, allowedLevels.contains(level) else { return off }
        let state = defaults.object(forKey: key + "_state") as? NSNumber
        return .init(enabled: state.map { CFGetTypeID($0) == CFBooleanGetTypeID() && $0.boolValue } == true, level: level)
    }

    func save(_ setting: AlertSetting, to defaults: UserDefaults) {
        if singleValue {
            let text = isTemperature ? String(setting.level) : String(Double(setting.level) / 100)
            defaults.set(setting.enabled ? text : "", forKey: key)
            return
        }
        defaults.set(setting.enabled, forKey: key + "_state")
        if self == .ramSwap, let unit = setting.swapUnit { defaults.set(unit.rawValue, forKey: key + "_unit") }
        if hasValueKey {
            if self == .ramPressure {
                defaults.set(setting.level == 4 ? "critical" : "warning", forKey: valueKey)
            } else {
                defaults.set(setting.level, forKey: valueKey)
            }
        }
    }

    private static func whole(_ raw: Any?) -> Int? {
        guard let n = raw as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(), !CFNumberIsFloatType(n) else { return nil }
        return n as? Int
    }

    private static let legacySwapSizes = ["512", "1024", "1536", "2048", "2560", "5120", "7680", "10240", "16384"]

    /// Bound identifiers to the SMC and HID reader formats.
    public static func savedSensor(_ key: String) -> AlertMetric? {
        guard key.hasPrefix("sensor_"), key.hasSuffix("_notification") else { return nil }
        let id = String(key.dropFirst(7).dropLast(13))
        let fourCC = id.utf8.count == 4 && id.utf8.allSatisfy { (32...126).contains($0) }
        if (fourCC && id.first == "T") || ["Average CPU", "Average GPU", "Hottest CPU", "Hottest GPU"].contains(id) {
            return .temperature(id)
        }
        if (fourCC && id.first == "F" && id.dropFirst().first?.isNumber == true && id.hasSuffix("Ac")) || id == "Fastest fan" {
            return .fan(id)
        }
        // HID products use their published display name instead of an SMC fourCC.
        if (5...128).contains(id.utf8.count), id.utf8.allSatisfy({ (32...126).contains($0) }),
           !["_notification", "_popup", "_chart"].contains(where: id.hasSuffix) { return .temperature(id) }
        return nil
    }

    /// Archive, reset and import use the same names and level lists as the live observer.
    public static func preferenceRule(for name: String) -> ((Any) -> Bool)? {
        let fixed: [Self] = [.cpuTotal, .cpuSystem, .cpuUser, .efficiency, .performance, .superCores, .ramUsed,
                             .ramFree, .ramPressure, .ramSwap, .gpuUsage, .diskUsed, .batteryLow, .batteryHigh,
                             .networkInterface, .networkLocalIP, .networkPublicIP, .networkWiFi, .networkConnection]
        func stringRule(_ metric: Self) -> (Any) -> Bool { { ($0 as? String) == "" || metric.decodeString($0) != nil } }
        if name == Self.ramSwap.key { return { ($0 as? String).map { $0.isEmpty || legacySwapSizes.contains($0) } == true } }
        if name == Self.ramSwap.key + "_unit" { return { ($0 as? String).flatMap(SwapSizeUnit.init(rawValue:)) != nil } }
        if let sensor = savedSensor(name) { return stringRule(sensor) }
        if name.hasPrefix("ble_"), name.hasSuffix("_notification") {
            let id = String(name.dropFirst(4).dropLast(13))
            guard (1...128).contains(id.utf8.count), id.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
            return stringRule(.bluetoothBattery(id))
        }
        for metric in fixed {
            if !metric.singleValue && name == metric.key + "_state" {
                return { ($0 as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true }
            }
            if metric.hasValueKey && name == metric.valueKey {
                if metric == .ramPressure { return { metric.decodeString($0) != nil } }
                return { whole($0).map(metric.allowedLevels.contains) == true }
            }
            if name == metric.legacyKey || (metric.singleValue && name == metric.key) { return stringRule(metric) }
        }
        return nil
    }
}
