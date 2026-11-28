import AppKit
import MonitoringCore
import SettingsUI
import SensorsFeature

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preferences = MonitorPreferences()
    let generalState = AppGeneralSettingsState()
    let collector = MetricCollector()
    let alerts = AppAlerts()
    let processLists = ProcessLists()
    var settings: SettingsWindow?
    var sensorChoices: [SensorChoice] = []
    var interfaces: [String] = []
    var inventoryTask: Task<Void, Never>?
    private var generation: UInt = 0
    private var sleeping = false
    private var shuttingDown = false
    private(set) var latest: [Metric: MetricReading] = [:]

    lazy var statusItems = StatusItems(
        open: { [weak self] metric, button in self?.showPopup(metric, at: button) },
        settings: { [weak self] metric in self?.showSettings(metric) }
    )
    lazy var popups = ModulePopups(settings: { [weak self] in self?.showSettings($0) },
                                    visibilityChanged: { [weak self] metric, shown in
        self?.visibilityChanged(metric, shown: shown)
    })
    private lazy var sampling = SamplingLoop { [weak self] in await self?.sample($0) }
    private lazy var details = SamplingLoop { [weak self] in await self?.sampleDetails($0) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        startGeneralSettings()
        applyPreferences()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings(nil)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !shuttingDown else { return .terminateLater }
        shuttingDown = true
        generation &+= 1
        sampling.configure([:])
        details.configure([:])
        Task {
            do { try await collector.flush() }
            catch {
                let alert = NSAlert()
                alert.messageText = "Network totals could not be saved."
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "Keep running")
                alert.addButton(withTitle: "Quit anyway")
                if alert.runModal() != .alertSecondButtonReturn {
                    shuttingDown = false
                    applyPreferences()
                    sender.reply(toApplicationShouldTerminate: false)
                    return
                }
            }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    @objc private func willSleep() {
        sleeping = true
        applyPreferences()
    }

    @objc private func didWake() {
        sleeping = false
        applyPreferences()
    }

    func applyPreferences() {
        generation &+= 1
        let enabled = Metric.allCases.filter { preferences.isEnabled($0) }
        statusItems.configure(enabled: enabled, paused: preferences.paused, styles: widgetStyles, colors: widgetColors,
                              combined: UserDefaults.standard.bool(forKey: "combinedModules"))
        popups.refreshDisplayPreferences()
        let active = sleeping || preferences.paused ? [] : enabled
        let activeSet = Set(active)
        latest = latest.filter { activeSet.contains($0.key) }
        popups.closeDisabled(activeSet)
        for metric in Metric.allCases where !activeSet.contains(metric) {
            alerts.suspend(metric)
        }
        let interface = preferences.selectedInterface
        Task {
            await collector.selectInterface(interface)
            await collector.release(except: activeSet)
        }
        let periods = active.map { ($0, preferences.interval(for: $0)) }
        sampling.configure(Dictionary(uniqueKeysWithValues: periods))
        scheduleDetails()
        settings?.update(settingsModel)
    }

    private func sample(_ due: [Metric]) async {
        let version = generation
        var temperature: SensorReading?
        for metric in due.sorted(by: { $0 == .sensors && $1 != .sensors }) {
            guard generation == version else { return }
            let sensorPanel = metric == .sensors ? popups.visibleController(for: .sensors) : nil
            let reading = await collector.read(metric, selectedSensor: preferences.selectedSensor,
                                               sensorDetails: sensorPanel != nil,
                                               needsTemperature: popups.isVisible(.cpu) && due.contains(.cpu))
            guard generation == version else { return }
            if metric == .network, popups.isVisible(.network),
               latest[.network]?.interfaceName != reading.interfaceName {
                loadNetworkConfiguration(forPopup: true)
            }
            latest[metric] = reading
            statusItems.update(reading)
            alerts.observe(reading)
            if case let .sensors(sample) = reading {
                temperature = sample.readings.first { $0.key == "Average CPU" }
            }
            if metric == .cpu, popups.isVisible(.cpu) {
                let details = await collector.cpuDetails(sharedTemperature: temperature)
                if version == generation { popups.update(reading, details: details) }
            } else {
                popups.update(reading, sensorDetailsLoaded: sensorPanel != nil && sensorPanel === popups.visibleController(for: .sensors))
            }
        }
    }

    private func visibilityChanged(_ metric: Metric, shown: Bool) {
        if shown, metric == .sensors || metric == .cpu { sampling.request(metric) }
        if metric == .cpu, !shown {
            let sensorsEnabled = preferences.isEnabled(.sensors)
            Task {
                await processLists.endCPUList()
                await collector.endCPUDetails(sensorsEnabled: sensorsEnabled)
            }
        }
        if metric == .network, shown { loadNetworkConfiguration(forPopup: true) }
        scheduleDetails()
    }

    private func scheduleDetails() {
        let metrics: [Metric] = [.cpu, .ram]
        let visible = metrics.filter { !sleeping && !shuttingDown && !preferences.paused &&
            preferences.isEnabled($0) && popups.isVisible($0) && preferences.processLimit(for: $0) > 0 }
        details.configure(Dictionary(uniqueKeysWithValues: visible.map { ($0, preferences.processInterval(for: $0)) }))
    }

    private func sampleDetails(_ metrics: [Metric]) async {
        let version = generation
        for metric in metrics {
            guard version == generation, let panel = popups.visibleController(for: metric) else { continue }
            let rows = await processLists.rows(for: metric, limit: preferences.processLimit(for: metric),
                                               combined: preferences.combinedRAMProcesses)
            guard let rows, version == generation, panel === popups.visibleController(for: metric) else { continue }
            popups.setProcesses(rows, for: metric)
        }
    }

    private func showPopup(_ metric: Metric, at button: NSStatusBarButton) {
        popups.toggle(metric, at: button, reading: latest[metric], processLimit: preferences.processLimit(for: metric))
    }
}
