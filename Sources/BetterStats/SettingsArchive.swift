import AlertFeature
import Foundation
import MonitoringCore
import SettingsUI
import StatsUI

/// Only this allowlist crosses the file boundary. Defaults also contains AppKit and OS-owned state.
@MainActor
struct SettingsArchive {
    static let byteLimit = 1_048_576
    private let values: [String: Any]
    private typealias Rule = (Any) -> Bool

    static func export(_ domain: [String: Any]) throws -> Data {
        let settings = domain.filter { rule(for: $0.key) != nil }
        try validate(settings)
        let data = try PropertyListSerialization.data(fromPropertyList: [
            "format": "BetterStats.settings", "version": 1, "settings": settings
        ], format: .xml, options: 0)
        guard data.count <= byteLimit else { throw ArchiveError.size }
        return data
    }

    init(_ data: Data) throws {
        guard data.count <= Self.byteLimit else { throw ArchiveError.size }
        let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        guard let root = plist as? [String: Any], root["format"] as? String == "BetterStats.settings",
              let version = root["version"].flatMap(Self.integer), version == 1,
              let values = root["settings"] as? [String: Any] else { throw ArchiveError.format }
        try Self.validate(values)
        self.values = values
    }

    func replacingSettings(in domain: [String: Any]) -> [String: Any] {
        Self.reset(domain).merging(values) { _, saved in saved }
    }

    static func reset(_ domain: [String: Any]) -> [String: Any] {
        domain.filter { rule(for: $0.key) == nil }
    }

    private static func validate(_ settings: [String: Any]) throws {
        for (key, value) in settings {
            guard let rule = rule(for: key) else { throw ArchiveError.unknown }
            guard rule(value) else { throw ArchiveError.invalid(key) }
        }
    }

    // NSNumber bridges booleans and integral-valued reals to Int. A plist setting must keep its type.
    private static func integer(_ raw: Any) -> Int? {
        guard let n = raw as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(),
              !CFNumberIsFloatType(n) else { return nil }
        return n as? Int
    }

    private static let boolean: Rule = { raw in
        guard let n = raw as? NSNumber else { return false }
        return CFGetTypeID(n) == CFBooleanGetTypeID()
    }

    private static func strings(_ choices: [String]) -> Rule {
        { ($0 as? String).map(choices.contains) == true }
    }

    private static let rules: [String: Rule] = {
        var rules: [String: Rule] = [
            "pause": boolean, "combinedModules": boolean, "dockIcon": boolean,
            "CPU_hyperhreading": boolean, "RAM_combinedProcesses": boolean,
            "Network_notifications_interface_state": boolean,
            "temperature_units": strings(TemperatureChoice.allCases.map(\.rawValue)),
            "update-interval": strings(UpdateInterval.allCases.map(\.rawValue)),
            "Sensors_popup_fanValue": strings(["rpm", "percentage"]),
            "Network_base": strings(["bit", "byte"]),
            "Network_speedUnit": { raw in
                (raw as? String).map { ["AUTO", "KB", "MB", "GB", "TB"].contains($0.uppercased()) } == true
            },
            "Network_interface": { raw in
                guard let s = raw as? String else { return false }
                return (1..<Int(IFNAMSIZ)).contains(s.utf8.count) && !s.contains("/") && s.utf8.allSatisfy { (33...126).contains($0) }
            },
            "Sensors_sensor": { raw in
                guard let s = raw as? String else { return false }
                return (1...128).contains(s.utf8.count) && s.rangeOfCharacter(from: .controlCharacters) == nil
            }
        ]
        let interval: Rule = { integer($0).flatMap(SampleInterval.init(rawValue:)) != nil }
        let history: Rule = { integer($0).map((1...1024).contains) == true }
        for module in WidgetModule.allCases {
            let key = module.rawValue
            rules[key + "_state"] = boolean
            rules[key + "_updateInterval"] = interval
            rules[key + "_widget"] = strings(module.styles.map(\.rawValue))
            rules[key + "_widgetColor"] = strings(WidgetColor.options(for: module).map(\.rawValue))
            if module == .cpu || module == .ram {
                rules[key + "_updateTopInterval"] = interval
                rules[key + "_processes"] = { integer($0).map([0, 3, 5, 8, 10, 15].contains) == true }
                rules[key + "_lineChartHistory"] = history
            }
        }
        rules["Network_chartHistory"] = history
        for base in ["CPU_notifications_totalLoad", "CPU_notifications_systemLoad", "CPU_notifications_userLoad",
                     "CPU_notifications_eCoresLoad", "CPU_notifications_pCoresLoad", "CPU_notifications_sCoresLoad",
                     "RAM_notifications_total", "RAM_notifications_free"] {
            rules[base + "_state"] = boolean
            rules[base + "_value"] = { integer($0).map((1...100).contains) == true }
            rules[base == "RAM_notifications_total" ? "RAM_notifications_totalUsage" : base] = { raw in
                guard let s = raw as? String else { return false }
                return s.isEmpty || Double(s).map((0.01...1).contains) == true
            }
        }
        return rules
    }()

    private static func rule(for key: String) -> Rule? {
        if let rule = rules[key] { return rule }
        guard key.hasPrefix("sensor_"), key.hasSuffix("_notification") else { return nil }
        let sensor = String(key.dropFirst(7).dropLast(13))
        let fourCC = sensor.utf8.count == 4 && sensor.utf8.allSatisfy { (32...126).contains($0) }
        let levels: [Double]
        if (fourCC && sensor.first == "T") || ["Average CPU", "Average GPU", "Hottest CPU", "Hottest GPU"].contains(sensor) {
            levels = AlertMetric.temperature(sensor).allowedLevels.map(Double.init)
        } else if (fourCC && sensor.first == "F" && sensor.dropFirst().first?.isNumber == true && sensor.hasSuffix("Ac")) || sensor == "Fastest fan" {
            levels = AlertMetric.fan(sensor).allowedLevels.map { Double($0) / 100 }
        } else { return nil }
        return { raw in
            guard let s = raw as? String else { return false }
            return s.isEmpty || Double(s).map(levels.contains) == true
        }
    }

    enum ArchiveError: LocalizedError {
        case size, format, unknown, invalid(String)
        var errorDescription: String? {
            switch self {
            case .size: "The settings file exceeds the 1 MB limit."
            case .format: "Choose a version 1 settings file exported by Better Stats."
            case .unknown: "The file contains settings this version of Better Stats does not recognize."
            case .invalid(let key): "The value for “\(key)” is not a supported setting."
            }
        }
    }
}
