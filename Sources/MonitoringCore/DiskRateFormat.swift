import Foundation

public struct DiskRateFormat: Equatable, Sendable {
    public let base: NetworkSpeedBase
    public let unit: NetworkSpeedUnit
    public static let changed = Notification.Name.modulePreferencesChanged

    public init(_ defaults: UserDefaults = .standard) {
        base = defaults.string(forKey: DiskSetting.base.rawValue).flatMap(NetworkSpeedBase.init(rawValue:)) ?? .byte
        unit = NetworkSpeedUnit(rawValue: defaults.string(forKey: DiskSetting.unit.rawValue)?.uppercased() ?? "") ?? .auto
    }

    public func speed(_ bytesPerSecond: Double?) -> String? { unit.speed(bytesPerSecond, base: base) }
}

public extension NetworkSpeedUnit {
    /// Stats uses decimal speed units with two decimal places when the unit is fixed (Kit/helpers.swift).
    func speed(_ bytes: Double?, base: NetworkSpeedBase) -> String? {
        guard let bytes, bytes >= 0 else { return nil }
        let value = bytes * (base == .bit ? 8 : 1)
        guard value.isFinite else { return nil }
        let (scale, prefix): (Double, String) = switch (self, value) {
        case (.TB, _), (.auto, 1e12...): (1e12, "T")
        case (.GB, _), (.auto, 1e9...): (1e9, "G")
        case (.MB, _), (.auto, 1e6...): (1e6, "M")
        default: (1e3, "K")
        }
        let precision = self != .auto ? 2 : (scale >= 1e9 || (scale == 1e6 && value < 1e8) ? 1 : 0)
        let amount = self == .auto && value < 1e3 ? 0 : value / scale
        return String(format: "%.*f ", precision, amount) + prefix + (base == .bit ? "b/s" : "B/s")
    }
}
