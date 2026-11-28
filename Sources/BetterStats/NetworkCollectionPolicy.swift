import Foundation
import MonitoringCore
import NetworkFeature

/// Lives on MetricCollector, longer than the reader, so pausing does not repeat an at-start reset.
struct NetworkCollectionPolicy {
    private var settings: NetworkPreferences
    private let defaults: UserDefaults
    private var next: Date?
    private var resetAtStart = true
    private static let deadlineKey = "Network_usageReset_next"
    private static let periodKey = "BetterStats.networkResetPeriod"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = NetworkPreferences(defaults)
        let stamp = defaults.double(forKey: Self.deadlineKey)
        let stored = defaults.string(forKey: Self.periodKey)
        if stamp.isFinite, stamp > 0, stored == nil || stored == settings.reset.rawValue {
            next = Date(timeIntervalSince1970: stamp)
        }
    }

    mutating func configure(_ settings: NetworkPreferences) {
        if self.settings.reset != settings.reset {
            next = nil
            defaults.removeObject(forKey: Self.deadlineKey)
            resetAtStart = true
        }
        self.settings = settings
    }

    mutating func read(_ reader: NetworkReader, processLimit: Int) throws -> NetworkSample {
        try checkReset(now: Date(), reset: reader.resetTotals)
        return try reader.read(processBased: settings.accounting == .process, processLimit: settings.showsProcesses ? processLimit : 0,
                               adjustVPN: settings.vpnAdjustment)
    }

    mutating func checkReset(now: Date, reset: () throws -> Void) throws {
        switch settings.reset {
        case .never: return
        case .atStart:
            if resetAtStart { try reset(); resetAtStart = false }
        default:
            if let next {
                guard now >= next else { return }
                try reset()
            }
            next = settings.reset.next(after: now)
            defaults.set(next?.timeIntervalSince1970, forKey: Self.deadlineKey)
            defaults.set(settings.reset.rawValue, forKey: Self.periodKey)
        }
    }
}
