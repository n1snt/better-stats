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
    var sensorOptions = SensorModulePreferences()
    var networkOptions = NetworkPreferences()
    let networkDetails = AppNetworkDetails()
    private var generation: UInt = 0
    private var sleeping = false
    private var shuttingDown = false
    private(set) var latest: [Metric: MetricReading] = [:]

    lazy var statusItems = StatusItems(
        overview: { [weak self] metric, reading, widget in
            var summary = CombinedSummaryReading(reading, widget: widget, history: self?.popups.history(for: metric))
            if case .network = reading, let network = self?.networkDetails {
                if let local = network.snapshot?.localIPv4.first?.debugDescription ?? network.snapshot?.localIPv6.first?.debugDescription {
                    summary.details.append("Local \(local)")
                }
                if let address = network.probes.address { summary.details.append("Public \(address)") }
            }
            return summary
        },
        open: { [weak self] metric, button in self?.showPopup(metric, at: button) },
        settings: { [weak self] page in self?.showSettings(page) }
    )
    lazy var popups = ModulePopups(settings: { [weak self] in self?.showSettings(.module($0)) },
                                    visibilityChanged: { [weak self] metric, shown in
        self?.visibilityChanged(metric, shown: shown)
    })
    private lazy var hotKeys = PopupHotKeys { [weak self] metric in
        guard let self, let button = statusItems.anchor(for: metric) else { return }
        showPopup(metric, at: button)
    }
    private lazy var sampling = SamplingLoop { [weak self] in await self?.sample($0) }
    private lazy var details = SamplingLoop { [weak self] in await self?.sampleDetails($0) }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let center = NSWorkspace.shared.notificationCenter
        NotificationCenter.default.addObserver(self, selector: #selector(modulePreferencesChanged),
                                               name: .modulePreferencesChanged, object: nil)
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        startGeneralSettings()
        applyPreferences()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings(.dashboard)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.stop()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !shuttingDown else { return .terminateLater }
        shuttingDown = true
        configureNetworkMonitoring(active: false)
        hotKeys.stop()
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

    @objc private func modulePreferencesChanged(_ notification: Notification) {
        if notification.userInfo?["widgetAppearanceOnly"] as? Bool == true, let metric = notification.object as? Metric {
            statusItems.refreshAppearance(for: metric)
            return
        }
        popups.reloadHistoryLimits()
        applyPreferences()
        if notification.userInfo?["reloadSensorInventory"] as? Bool == true { loadSensors() }
        for metric in Metric.allCases where popups.isVisible(metric) { sampling.request(metric) }
    }

    func applyPreferences() {
        generation &+= 1
        sensorOptions = SensorModulePreferences()
        networkOptions = NetworkPreferences()
        let styles = activeWidgetStyles
        let sensorStyles = styles[.sensors] ?? []
        sensorOptions.limitStackReads(stackVisible: sensorStyles.contains(.stack), fanBarVisible: sensorStyles.contains(.barChart))
        let enabled = Metric.allCases.filter { preferences.isEnabled($0) }
        statusItems.configure(enabled: enabled, paused: preferences.paused, styles: widgetStyles, colors: widgetColors,
                              combined: UserDefaults.standard.bool(forKey: "combinedModules"), activeStyles: styles)
        popups.refreshDisplayPreferences()
        let active = sleeping || shuttingDown || preferences.paused ? [] : enabled
        let activeSet = Set(active)
        hotKeys.configure(enabled: activeSet)
        latest = latest.filter { activeSet.contains($0.key) }
        popups.closeDisabled(activeSet)
        configureNetworkMonitoring(active: activeSet.contains(.network))
        for metric in Metric.allCases where !activeSet.contains(metric) {
            alerts.suspend(metric)
        }
        let interface = preferences.selectedInterface
        Task { await collector.configure(active: activeSet, interface: interface) }
        let periods = active.map { ($0, preferences.interval(for: $0)) }
        sampling.configure(Dictionary(uniqueKeysWithValues: periods))
        scheduleDetails()
        settings?.update(settingsModel)
    }

    private func sample(_ due: [Metric]) async {
        let version = generation
        var temperature: SensorReading?
        let selectedSensor = preferences.selectedSensor
        let netProcesses = due.contains(.network) && popups.isVisible(.network) && popups.shows("Top processes", in: .network)
            ? preferences.processLimit(for: .network) : 0
        for metric in due.sorted(by: { $0 == .sensors && $1 != .sensors }) {
            guard generation == version else { return }
            let sensorPanel = metric == .sensors ? popups.visibleController(for: .sensors) : nil
            let raw = await collector.read(metric, selectedSensor: selectedSensor,
                                               popupVisible: popups.needsDetailSample(for: metric),
                                               needsTemperature: popups.isVisible(.cpu) && popups.shows("Summary", in: .cpu) && due.contains(.cpu),
                                               sensorOptions: sensorOptions, alertKeys: alerts.sensorKeys,
                                               networkOptions: networkOptions, networkProcessLimit: netProcesses)
            guard generation == version else { return }
            let reading = withNetworkProbeStatus(raw)
            if metric == .network, popups.isVisible(.network),
               latest[.network]?.interfaceName != reading.interfaceName {
                loadNetworkConfiguration(forPopup: true)
            }
            latest[metric] = reading
            let connected: Bool? = switch networkDetails.probes.status {
            case .reachable: true
            case .unreachable: false
            default: networkOptions.probeHost.isEmpty ? networkDetails.reachable : nil
            }
            if alerts.observe(reading) { settings?.update(settingsModel) }
            if case let .sensors(sample) = reading {
                temperature = sample.readings.first { $0.key == "Average CPU" }
            }
            if metric == .cpu, popups.isVisible(.cpu) {
                let summary = popups.shows("Summary", in: .cpu)
                let details = await collector.cpuDetails(sharedTemperature: temperature, temperatureNeeded: summary,
                                                        frequencyNeeded: summary || popups.shows("Frequency", in: .cpu),
                                                        limitsNeeded: popups.shows("Details", in: .cpu))
                guard version == generation else { return }
                popups.update(reading, details: details)
            } else {
                popups.update(reading, sensorDetailsLoaded: sensorPanel != nil && sensorPanel === popups.visibleController(for: .sensors))
            }
            statusItems.update(reading, networkConnected: connected)
            settings?.sampleDidChange(metric)
        }
    }

    private func visibilityChanged(_ metric: Metric, shown: Bool) {
        if shown { sampling.request(metric) }
        if metric == .cpu, !shown {
            let sensorsEnabled = preferences.isEnabled(.sensors)
            Task {
                await processLists.endCPUList()
                await collector.endCPUDetails(sensorsEnabled: sensorsEnabled)
            }
        }
        if metric == .network {
            if shown { loadNetworkConfiguration(forPopup: true) }
            else {
                endNetworkConfiguration()
                Task { await collector.endNetworkProcessList() }
            }
        }
        scheduleDetails()
    }

    private func scheduleDetails() {
        let metrics: [Metric] = [.cpu, .ram]
        let visible = metrics.filter { !sleeping && !shuttingDown && !preferences.paused &&
            preferences.isEnabled($0) && popups.isVisible($0) && popups.shows("Top processes", in: $0)
                && preferences.processLimit(for: $0) > 0 }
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
