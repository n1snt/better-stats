import Foundation
import CoreFoundation

public enum NetworkAccounting: String, CaseIterable, Sendable { case interface, process }
public enum NetworkSpeedBase: String, CaseIterable, Sendable { case byte, bit }
public enum NetworkSpeedUnit: String, CaseIterable, Sendable { case auto, KB, MB, GB, TB }
public enum NetworkResetPeriod: String, CaseIterable, Sendable {
    case never = "Never", atStart = "At start", day = "Once per day", week = "Once per week", month = "Once per month"

    public func next(after now: Date, calendar: Calendar = .current) -> Date? {
        let component: Calendar.Component
        switch self {
        case .day: component = .day
        case .week: component = .weekOfYear
        case .month: component = .month
        case .never, .atStart: return nil
        }
        return calendar.dateInterval(of: component, for: now)?.end
    }
}
public enum PublicIPRefresh: String, CaseIterable, Sendable {
    case never, hour, halfDay = "12", day = "24"
    public var hours: Int? {
        switch self { case .never: nil; case .hour: 1; case .halfDay: 12; case .day: 24 }
    }
}
public enum NetworkProbeMode: String, CaseIterable, Sendable { case icmp, http }
public enum NetworkThresholdUnit: String, CaseIterable, Sendable {
    case byte, KB, MB, GB, TB
    var scale: Double {
        switch self { case .byte: 1; case .KB: 1e3; case .MB: 1e6; case .GB: 1e9; case .TB: 1e12 }
    }
}

public struct NetworkPreferences: Equatable, Sendable {
    public enum Key {
        public static let accounting = "Network_reader", base = "Network_base", unit = "Network_speedUnit"
        public static let reset = "Network_usageReset", publicIP = "Network_publicIP", refresh = "Network_publicIPRefreshInterval"
        public static let thresholdOn = "Network_widgetActivationThresholdState", threshold = "Network_widgetActivationThreshold"
        public static let thresholdUnit = "Network_widgetActivationThresholdSize", mode = "Network_connectivityMode"
        public static let icmp = "Network_ICMPHost", http = "Network_HTTPHost", interval = "Network_updateICMPInterval"
        public static let vpn = "Network_VPNMode", text = "Network_textWidgetValue"
    }
    public static let changed = Notification.Name.modulePreferencesChanged
    public let accounting: NetworkAccounting
    public let base: NetworkSpeedBase
    public let unit: NetworkSpeedUnit
    public let reset: NetworkResetPeriod
    public let publicIP: Bool
    public let refresh: PublicIPRefresh
    public let threshold: Double?
    public let probeMode: NetworkProbeMode
    public let probeHost: String
    public let probeInterval: SampleInterval
    public let showsProcesses: Bool
    public let vpnAdjustment: Bool
    public let textTemplate: String
    public let textWidgetEnabled: Bool

    public init(_ defaults: UserDefaults = .standard) {
        func choice<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap(T.init(rawValue:)) ?? fallback
        }
        accounting = choice(Key.accounting, .interface)
        base = choice(Key.base, .byte)
        unit = NetworkSpeedUnit(rawValue: defaults.string(forKey: Key.unit)?.uppercased() ?? "") ?? .auto
        reset = choice(Key.reset, .never)
        publicIP = defaults.bool(forKey: Key.publicIP)
        refresh = choice(Key.refresh, .never)
        let amount = defaults.object(forKey: Key.threshold) as? Int ?? 1
        threshold = defaults.bool(forKey: Key.thresholdOn) && (1...1024).contains(amount)
            ? Double(amount) * choice(Key.thresholdUnit, NetworkThresholdUnit.MB).scale : nil
        probeMode = choice(Key.mode, .icmp)
        probeHost = defaults.string(forKey: probeMode == .icmp ? Key.icmp : Key.http) ?? ""
        probeInterval = SampleInterval(rawValue: defaults.integer(forKey: Key.interval)) ?? .standard
        showsProcesses = !Metric.network.hiddenPopupSections(in: defaults).contains("Top processes")
        vpnAdjustment = defaults.bool(forKey: Key.vpn)
        textTemplate = defaults.string(forKey: Key.text) ?? "$addr.public - $status"
        let widgets = defaults.stringArray(forKey: "Network_activeStyles") ?? []
        textWidgetEnabled = widgets.isEmpty ? defaults.string(forKey: "Network_widget") == "text" : widgets.contains("text")
    }

    public func widgetRates(upload: Double, download: Double) -> (upload: Double, download: Double) {
        guard upload.isFinite, download.isFinite, upload >= 0, download >= 0,
              let threshold, max(upload, download) < threshold else { return (upload, download) }
        return (0, 0)
    }

    public func speed(_ bytesPerSecond: Double) -> String? {
        let value = bytesPerSecond * (base == .bit ? 8 : 1)
        guard value.isFinite, value >= 0 else { return nil }
        let fixed = unit != .auto
        let factor: Double
        let prefix: String
        switch (unit, value) {
        case (.TB, _), (.auto, 1e12...): (factor, prefix) = (1e12, "T")
        case (.GB, _), (.auto, 1e9...): (factor, prefix) = (1e9, "G")
        case (.MB, _), (.auto, 1e6...): (factor, prefix) = (1e6, "M")
        default: (factor, prefix) = (1e3, "K")
        }
        let digits = fixed ? 2 : (factor >= 1e9 || (factor == 1e6 && value < 1e8) ? 1 : 0)
        let number = !fixed && value < 1e3 ? 0 : value / factor
        return String(format: "%.*f %@", digits, number, prefix + (base == .bit ? "b/s" : "B/s"))
    }

    public static func validates(key: String, value: Any) -> Bool? {
        func matches<T: RawRepresentable>(_ type: T.Type) -> Bool where T.RawValue == String {
            (value as? String).flatMap(T.init(rawValue:)) != nil
        }
        switch key {
        case Key.accounting: return matches(NetworkAccounting.self)
        case Key.base: return matches(NetworkSpeedBase.self)
        case Key.unit: return (value as? String).map { ["AUTO","KB","MB","GB","TB"].contains($0.uppercased()) } == true
        case Key.reset: return matches(NetworkResetPeriod.self)
        case Key.refresh: return matches(PublicIPRefresh.self)
        case Key.thresholdUnit: return matches(NetworkThresholdUnit.self)
        case Key.mode: return matches(NetworkProbeMode.self)
        case Key.publicIP, Key.thresholdOn, Key.vpn: return (value as? NSNumber).map { CFGetTypeID($0) == CFBooleanGetTypeID() } == true
        case Key.threshold, Key.interval:
            guard let n = value as? NSNumber, CFGetTypeID(n) == CFNumberGetTypeID(), !CFNumberIsFloatType(n),
                  let amount = n as? Int else { return false }
            return key == Key.threshold ? (1...1024).contains(amount) : SampleInterval(rawValue: amount) != nil
        case Key.icmp, Key.http, Key.text:
            return (value as? String).map { $0.utf8.count <= 2048 && $0.rangeOfCharacter(from: .controlCharacters) == nil } == true
        default: return nil
        }
    }
}
