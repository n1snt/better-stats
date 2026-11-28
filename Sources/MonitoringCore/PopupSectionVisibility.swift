import Foundation

public extension Metric {
    var popupSections: [String] {
        switch self {
        case .cpu: ["Summary", "Usage history", "Details", "Frequency", "Average load", "Per-core usage", "Top processes"]
        case .gpu: ["Graphics processor", "History", "Memory usage history", "Top processes"]
        case .ram: ["Summary", "Usage history", "Memory breakdown", "Details", "Swap", "Top processes"]
        case .disk: ["Volume", "Activity", "SMART", "Read history", "Write history", "Per-volume read history", "Per-volume write history", "Top processes"]
        case .sensors: ["Selected sensor", "Fans", "Temperature", "Voltage", "Current", "Power", "Energy"]
        case .network: ["Bandwidth", "Download history", "Upload history", "Interface", "Connection details", "Connectivity history", "Top processes"]
        case .battery: ["Battery", "Battery health", "Power adapter", "History", "Top processes"]
        case .bluetooth: ["Devices"]
        case .clock: ["Calendar", "Clocks", "Network time"]
        }
    }

    var hiddenSectionsKey: String { "\(rawValue)_hiddenPopupSections" }

    func hiddenPopupSections(in defaults: UserDefaults = .standard) -> Set<String> {
        if let titles = defaults.stringArray(forKey: hiddenSectionsKey) { return Set(titles) }
        if self == .clock, defaults.object(forKey: ClockPreferences.calendarKey) as? Bool == false { return ["Calendar"] }
        return []
    }
}
