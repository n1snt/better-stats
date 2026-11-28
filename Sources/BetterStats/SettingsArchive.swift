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
        let settings = try validate(domain, ignoringUnknown: true)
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
        self.values = try Self.validate(values)
    }

    func replacingSettings(in domain: [String: Any]) -> [String: Any] {
        Self.reset(domain).merging(values) { _, saved in saved }
    }

    static func reset(_ domain: [String: Any]) -> [String: Any] {
        domain.filter { accepts(NSNull(), for: $0.key) == nil }
    }

    private static func validate(_ domain: [String: Any], ignoringUnknown: Bool = false) throws -> [String: Any] {
        var settings = domain
        for (key, value) in domain {
            guard let accepted = accepts(value, for: key) else {
                guard ignoringUnknown else { throw ArchiveError.unknown }
                settings.removeValue(forKey: key)
                continue
            }
            guard accepted else { throw ArchiveError.invalid(key) }
        }
        if let order = settings[SensorModulePreferences.stackOrderKey] as? [String],
           !order.allSatisfy({ settings[SensorModulePreferences.Role.stack.key($0)] as? Bool == true }) {
            throw ArchiveError.invalid(SensorModulePreferences.stackOrderKey)
        }
        var shortcuts = Set<PopupShortcut>()
        for metric in Metric.allCases {
            let key = PopupShortcut.key(for: metric)
            if let shortcut = PopupShortcut(stored: settings[key]), !shortcuts.insert(shortcut).inserted {
                throw ArchiveError.invalid(key)
            }
        }
        var hasBarMode = false
        for mode: WidgetOption in [.perCore, .clusters, .splitValue] {
            let key = mode.key(for: .cpu, style: .barChart)
            if settings[key] as? Bool == true {
                guard !hasBarMode else { throw ArchiveError.invalid(key) }
                hasBarMode = true
            }
        }
        for module in WidgetModule.allCases {
            for style in module.styles where style == .lineChart || style == .networkChart {
                let frame = WidgetOption.frame.key(for: module, style: style)
                if settings[frame] as? Bool == true, settings[WidgetOption.box.key(for: module, style: style)] as? Bool == true {
                    throw ArchiveError.invalid(frame)
                }
            }
        }
        return settings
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

    private static func text(bytes: ClosedRange<Int>, characters: Int? = nil) -> Rule {
        { raw in
            guard let value = raw as? String, bytes.contains(value.utf8.count),
                  value.rangeOfCharacter(from: .controlCharacters) == nil else { return false }
            return characters.map { value.count <= $0 } ?? true
        }
    }

    private static func selection(_ choices: [String], minimum: Int = 0) -> Rule {
        { raw in
            guard let values = raw as? [String], (minimum...choices.count).contains(values.count) else { return false }
            return Set(values).count == values.count && values.allSatisfy(choices.contains)
        }
    }

    private static let rules: [String: Rule] = {
        var rules: [String: Rule] = [
            "pause": boolean, "combinedModules": boolean, "dockIcon": boolean,
            "CPU_hyperhreading": boolean, "RAM_combinedProcesses": boolean,
            "temperature_units": strings(TemperatureChoice.allCases.map(\.rawValue)),
            "update-interval": strings(UpdateInterval.allCases.map(\.rawValue)),
            ClockPreferences.ntpKey: boolean, ClockPreferences.calendarKey: boolean, ClockPreferences.weeksKey: boolean,
            ClockPreferences.listKey: { ($0 as? Data).flatMap(ClockPreferences.decode) != nil },
            BatteryWidgetOptions.Key.additional.rawValue: strings(BatteryWidgetOptions.Info.allCases.map(\.rawValue)),
            BatteryWidgetOptions.Key.mode.rawValue: strings(BatteryWidgetOptions.Info.details.map(\.rawValue)),
            BatteryWidgetOptions.Key.hideWhenFull.rawValue: boolean, BatteryWidgetOptions.Key.color.rawValue: boolean,
            BatteryWidgetOptions.Key.xl.rawValue: boolean, BatteryWidgetOptions.Key.chargerInside.rawValue: boolean,
            GPUSetting.device.rawValue: text(bytes: 0...1024), GPUSetting.showType.rawValue: boolean,
            RAMWidgetText.key: { ($0 as? String).map(RAMWidgetText.isValid) == true },
            DiskSetting.volume.rawValue: text(bytes: 0...1024), DiskSetting.removable.rawValue: boolean,
            DiskSetting.smart.rawValue: boolean, DiskSetting.ataSMART.rawValue: boolean,
            DiskSetting.smartInterval.rawValue: { integer($0).map(DiskSetting.smartIntervals.contains) == true },
            DiskSetting.text.rawValue: text(bytes: 0...4096, characters: 256),
            DiskSetting.base.rawValue: strings(NetworkSpeedBase.allCases.map(\.rawValue)),
            DiskSetting.unit.rawValue: { NetworkPreferences.validates(key: NetworkPreferences.Key.unit, value: $0) == true },
            "Sensors_unknown": boolean, "Sensors_hid": boolean,
            SensorModulePreferences.stackOrderKey: { SensorModulePreferences.decodeOrder($0) != nil },
            "Sensors_fanValue": strings(["rpm", "percentage"]),
            "Sensors_popup_fanValue": strings(["rpm", "percentage"]),
            "Network_interface": { raw in
                guard let s = raw as? String else { return false }
                return (1..<Int(IFNAMSIZ)).contains(s.utf8.count) && !s.contains("/") && s.utf8.allSatisfy { (33...126).contains($0) }
            },
            "Sensors_sensor": text(bytes: 1...128)
        ]
        let interval: Rule = { integer($0).flatMap(SampleInterval.init(rawValue:)) != nil }
        let history: Rule = { integer($0).map((1...1024).contains) == true }
        let processLimit: Rule = { integer($0).map([0, 3, 5, 8, 10, 15].contains) == true }
        for module in WidgetModule.allCases {
            let key = module.rawValue
            rules[key + "_state"] = boolean
            rules[key + "_updateInterval"] = interval
            let styles = module.styles.map(\.rawValue)
            rules[key + "_widget"] = strings(styles)
            rules[key + "_activeStyles"] = selection(styles, minimum: 1)
            let colors = WidgetColor.options(for: module).map(\.rawValue)
            rules[key + "_widgetColor"] = strings(colors)
            for style in module.styles {
                if style != .state {
                    rules[WidgetColor.overrideKey(module: module, style: style)] = strings(colors + [""])
                }
                if style == .lineChart || style == .networkChart {
                    rules[ChartWidgetOptions.Key.historyCount.key(module, style)] = {
                        integer($0).map(ChartWidgetOptions.counts.contains) == true
                    }
                    rules[ChartWidgetOptions.Key.scale.key(module, style)] = strings(ChartWidgetOptions.Scale.allCases.map(\.rawValue))
                }
                if style == .networkChart {
                    for direction: ChartWidgetOptions.Key in [.uploadColor, .downloadColor] {
                        rules[direction.key(module, style)] = strings(ChartWidgetOptions.directionColors.map(\.rawValue))
                    }
                }
                for option in WidgetOption.options(for: module, style: style) {
                    rules[option.key(for: module, style: style)] = boolean
                }
                if style == .speed {
                    for key in SpeedWidgetOptions.Key.allCases {
                        if let choices = key.choices { rules[key.key(module)] = strings(choices) }
                        else { rules[key.key(module)] = boolean }
                    }
                }
            }
            if [.cpu, .ram, .gpu].contains(module) {
                rules[key + "_updateTopInterval"] = interval
            }
            if [.cpu, .ram, .gpu, .disk, .network].contains(module) {
                rules[key + "_processes"] = processLimit
            }
        }
        let chartColor = strings(PopupPreferences.Color.allCases.map(\.rawValue))
        for cluster in WidgetCPUCluster.allCases { rules[cluster.colorKey] = chartColor }
        for metric in Metric.allCases {
            let prefix = metric.rawValue + "_"
            rules[metric.hiddenSectionsKey] = selection(metric.popupSections)
            rules[PopupShortcut.key(for: metric)] = { PopupShortcut(stored: $0) != nil }
            rules[prefix + "popup_openPinned"] = boolean
            guard metric.hasPopupChart else { continue }
            rules[prefix + metric.popupHistoryKey] = history
            rules[prefix + metric.popupColorKey] = chartColor
            guard metric != .sensors else { continue }
            rules[prefix + metric.popupScaleKey] = strings(PopupPreferences.Scale.allCases.map(\.rawValue))
            if metric.hasTwoPopupCharts {
                rules[prefix + metric.popupSecondaryColorKey] = chartColor
                rules[prefix + "reverseOrder"] = boolean
                rules[prefix + "chartFixedScale"] = { integer($0).map { $0 > 0 } == true }
                rules[prefix + "chartFixedScaleSize"] = strings(PopupPreferences.RateUnit.allCases.map(\.rawValue))
            } else {
                rules[prefix + "lineChartFixedScale"] = { integer($0).map((1...100).contains) == true }
            }
            if !metric.popupSegments.isEmpty {
                for segment in metric.popupSegments { rules[prefix + segment.key] = chartColor }
                rules[prefix + (metric == .cpu ? "idleColor" : "freeColor")] = chartColor
            }
        }
        return rules
    }()

    // nil means unknown key, false means recognized key with an invalid value.
    private static func accepts(_ value: Any, for key: String) -> Bool? {
        if let rule = rules[key] { return rule(value) }
        if SensorModulePreferences.preference(key) != nil { return boolean(value) }
        return CombinedPreferences.validates(key: key, value: value)
            ?? BatteryPreferences.validates(key: key, value: value)
            ?? NetworkPreferences.validates(key: key, value: value)
            ?? AlertMetric.preferenceRule(for: key)?(value)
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
