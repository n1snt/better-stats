import Foundation

public extension Notification.Name {
    static let modulePreferencesChanged = Notification.Name("BetterStats.ModulePreferencesChanged")
}

public enum Metric: String, CaseIterable, Sendable {
    case cpu = "CPU"
    case gpu = "GPU"
    case ram = "RAM"
    case disk = "Disk"
    case sensors = "Sensors"
    case network = "Network"
    case battery = "Battery"
    case bluetooth = "Bluetooth"
    case clock = "Clock"

    public var enabledByDefault: Bool { self == .cpu || self == .ram || self == .network }

    public func notifyWidgetAppearanceChanged() {
        NotificationCenter.default.post(name: .modulePreferencesChanged, object: self,
                                        userInfo: ["widgetAppearanceOnly": true])
    }
}

public enum SampleInterval: Int, CaseIterable, Sendable {
    public static let standard: Self = .two
    case one = 1, two = 2, three = 3, five = 5
    case ten = 10, fifteen = 15, thirty = 30, sixty = 60
}
