import Foundation

public enum TemperatureChoice: String, Sendable, CaseIterable {
    case system, celsius, fahrenheit
    var title: String {
        switch self {
        case .system: "System"
        case .celsius: "°C"
        case .fahrenheit: "°F"
        }
    }
}

public enum UpdateInterval: String, Sendable, CaseIterable {
    case never, launch, daily, weekly
    var title: String {
        switch self {
        case .never: "Never"
        case .launch: "On launch"
        case .daily: "Daily"
        case .weekly: "Weekly"
        }
    }

    public func delay(lastAttempt: Date?, now: Date = .now, onLaunch: Bool) -> TimeInterval? {
        let period: TimeInterval
        switch self {
        case .never: return nil
        case .launch: return onLaunch ? 0 : nil
        case .daily: period = 86_400
        case .weekly: period = 7 * 86_400
        }
        guard let lastAttempt else { return 0 }
        return min(period, max(0, period + lastAttempt.timeIntervalSince(now)))
    }
}

public enum LoginItemStatus: Equatable, Sendable {
    case off, on, needsApproval, unavailable, unsupported
}

public enum ReleaseStatus: Equatable, Sendable {
    case unchecked, checking, current, available(GeneralSettingsRelease), offline, noRelease, failed

    var message: String {
        switch self {
        case .unchecked: "Not checked yet."
        case .checking: "Checking GitHub…"
        case .current: "No newer release is available."
        case let .available(release): "Version \(release.tag) is available."
        case .offline: "Couldn’t reach GitHub. Check your connection and try again."
        case .noRelease: "GitHub has no public release for Better Stats."
        case .failed: "Couldn’t verify the latest release. Try again later."
        }
    }
}

public struct GeneralSettingsModel: Equatable, Sendable {
    public var temperature: TemperatureChoice = .system
    public var interval: UpdateInterval = .never
    public var dockIcon = false
    public var combinedModules = false
    public var login: LoginItemStatus = .unsupported
    public var release: ReleaseStatus = .unchecked

    public init() {}
}

public enum GeneralSettingsAction: Equatable, Sendable {
    case temperature(TemperatureChoice), interval(UpdateInterval), dockIcon(Bool), combinedModules(Bool)
    case login(Bool), refreshLogin, openLoginSettings
    case checkForUpdate, openRelease
    case export, importSettings, reset
}
