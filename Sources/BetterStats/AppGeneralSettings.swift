import AppKit
import ServiceManagement
import SettingsUI

@MainActor
final class AppGeneralSettingsState {
    var release = ReleaseStatus.unchecked
    var login = LoginItemStatus.unavailable
    var timer: Timer?
}

extension AppDelegate {
    private var updateInterval: UpdateInterval {
        UserDefaults.standard.string(forKey: "update-interval").flatMap(UpdateInterval.init(rawValue:)) ?? .never
    }

    var generalSettingsModel: GeneralSettingsModel {
        let defaults = UserDefaults.standard
        var model = GeneralSettingsModel()
        model.temperature = defaults.string(forKey: "temperature_units").flatMap(TemperatureChoice.init(rawValue:)) ?? .system
        model.interval = updateInterval
        model.combinedModules = defaults.bool(forKey: "combinedModules")
        model.dockIcon = NSApp.activationPolicy() == .regular
        model.release = generalState.release
        model.login = generalState.login
        return model
    }

    func startGeneralSettings() {
        restoreDockIcon()
        scheduleUpdateCheck(onLaunch: true)
    }

    func handleGeneral(_ action: GeneralSettingsAction) {
        let defaults = UserDefaults.standard
        switch action {
        case let .temperature(value):
            defaults.set(value.rawValue, forKey: "temperature_units")
            applyPreferences()
            return
        case let .combinedModules(enabled):
            defaults.set(enabled, forKey: "combinedModules")
            applyPreferences()
            return
        case let .dockIcon(enabled):
            if NSApp.setActivationPolicy(enabled ? .regular : .accessory) {
                defaults.set(enabled, forKey: "dockIcon")
                settings?.window?.makeKeyAndOrderFront(nil)
            }
        case let .interval(interval):
            defaults.set(interval.rawValue, forKey: "update-interval")
            scheduleUpdateCheck(onLaunch: false)
        case let .login(enabled):
            guard #available(macOS 13, *) else { return }
            do {
                if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                if SMAppService.mainApp.status != .requiresApproval { NSAlert(error: error).runModal() }
            }
            refreshLoginStatus()
        case .refreshLogin:
            let previous = generalState.login
            refreshLoginStatus()
            guard previous != generalState.login else { return }
        case .openLoginSettings:
            if #available(macOS 13, *) { SMAppService.openSystemSettingsLoginItems() }
            return
        case .checkForUpdate:
            checkForUpdate()
            return
        case .openRelease:
            if case let .available(release) = generalState.release {
                NSWorkspace.shared.open(release.url)
            }
            return
        case .export:
            SettingsBackup.export()
            return
        case .importSettings, .reset:
            let changed = action == .reset ? SettingsBackup.reset() : SettingsBackup.importSettings()
            guard changed else { return }
            restoreDockIcon()
            scheduleUpdateCheck(onLaunch: false)
            didRestorePreferences()
            return
        }
        settings?.update(settingsModel)
    }

    private func restoreDockIcon() {
        let policy: NSApplication.ActivationPolicy = UserDefaults.standard.bool(forKey: "dockIcon") ? .regular : .accessory
        if policy != NSApp.activationPolicy() { NSApp.setActivationPolicy(policy) }
    }

    private func refreshLoginStatus() {
        guard #available(macOS 13, *) else {
            generalState.login = .unsupported
            return
        }
        switch SMAppService.mainApp.status {
        case .enabled: generalState.login = .on
        case .notRegistered: generalState.login = .off
        case .requiresApproval: generalState.login = .needsApproval
        case .notFound: generalState.login = .unavailable
        @unknown default: generalState.login = .unavailable
        }
    }

    private func scheduleUpdateCheck(onLaunch: Bool) {
        generalState.timer?.invalidate()
        generalState.timer = nil
        guard generalState.release != .checking else { return }
        let previous = UserDefaults.standard.object(forKey: "lastReleaseCheck") as? Date
        guard let delay = updateInterval.delay(lastAttempt: previous, onLaunch: onLaunch) else { return }
        if delay == 0 {
            checkForUpdate()
        } else {
            let timer = Timer(timeInterval: delay, target: self, selector: #selector(scheduledCheck(_:)), userInfo: nil, repeats: false)
            timer.tolerance = min(300, delay * 0.1)
            RunLoop.main.add(timer, forMode: .common)
            generalState.timer = timer
        }
    }

    @objc private func scheduledCheck(_ timer: Timer) { checkForUpdate() }

    private func checkForUpdate() {
        guard generalState.release != .checking else { return }
        generalState.timer?.invalidate()
        generalState.timer = nil
        generalState.release = .checking
        UserDefaults.standard.set(Date(), forKey: "lastReleaseCheck")
        settings?.update(settingsModel)
        let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        Task {
            generalState.release = await Self.latestRelease(installed: installed)
            scheduleUpdateCheck(onLaunch: false)
            settings?.update(settingsModel)
        }
    }

    private nonisolated static func latestRelease(installed: String?) async -> ReleaseStatus {
        let url = URL(string: "https://api.github.com/repos/n1snt/better-stats/releases/latest")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("BetterStats", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse, response.url == url else { return .failed }
            return GeneralSettingsRelease.status(code: response.statusCode, data: data, installed: installed)
        } catch is URLError {
            return .offline
        } catch {
            return .failed
        }
    }
}
