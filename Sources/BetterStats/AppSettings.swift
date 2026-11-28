import AppKit
import MonitoringCore
import SettingsUI
import StatsUI

extension AppDelegate {
    var widgetStyles: [Metric: MenuBarStyle] {
        Dictionary(uniqueKeysWithValues: Metric.allCases.map { metric in
            let saved = UserDefaults.standard.string(forKey: "\(metric.rawValue)_widget").flatMap(MenuBarStyle.init(rawValue:))
            return (metric, saved.flatMap { metric.widgetModule.styles.contains($0) ? $0 : nil } ?? metric.widgetModule.defaultStyle)
        })
    }

    var widgetColors: [Metric: WidgetColor] {
        Dictionary(uniqueKeysWithValues: Metric.allCases.map { ($0, WidgetColor.saved(for: $0.widgetModule)) })
    }

    var settingsModel: SettingsModel {
        SettingsModel(
            enabled: Set(Metric.allCases.filter { preferences.isEnabled($0) }),
            intervals: Dictionary(uniqueKeysWithValues: Metric.allCases.map { ($0, preferences.interval(for: $0)) }),
            paused: preferences.paused,
            sensors: sensorChoices,
            selectedSensorID: preferences.selectedSensor,
            alerts: alerts.settings,
            styles: widgetStyles,
            processLimits: [.cpu: preferences.processLimit(for: .cpu), .ram: preferences.processLimit(for: .ram)],
            combinedRAMProcesses: preferences.combinedRAMProcesses,
            networkInterfaces: interfaces,
            selectedInterface: preferences.selectedInterface,
            processIntervals: [.cpu: preferences.processInterval(for: .cpu), .ram: preferences.processInterval(for: .ram)],
            colors: widgetColors,
            general: generalSettingsModel
        )
    }

    func showSettings(_ metric: Metric?) {
        if settings == nil {
            settings = SettingsWindow(model: settingsModel, onSelectModule: { [weak self] module in
                if module == .sensors { self?.loadSensors() }
                if module == .network { self?.loadNetworkConfiguration(forPopup: false) }
            }, onAction: { [weak self] in self?.handle($0) })
        }
        settings?.open(module: metric)
    }

    func didRestorePreferences() {
        alerts.reload()
        popups.reloadHistoryLimits()
        for metric: Metric in [.cpu, .ram] {
            popups.setProcessLimit(preferences.processLimit(for: metric), for: metric)
        }
        if popups.isVisible(.network) { loadNetworkConfiguration(forPopup: true) }
        applyPreferences()
    }

    private func handle(_ action: SettingsAction) {
        switch action {
        case let .general(action):
            handleGeneral(action)
            return
        case let .setEnabled(metric, enabled): preferences.setEnabled(enabled, for: metric)
        case let .setInterval(metric, interval): preferences.setInterval(interval, for: metric)
        case let .setPaused(paused): preferences.paused = paused
        case let .selectSensor(key): preferences.selectedSensor = key
        case let .setAlertThreshold(metric, percent): alerts.set(metric, percent: percent)
        case let .setStyle(metric, style): UserDefaults.standard.set(style.rawValue, forKey: "\(metric.rawValue)_widget")
        case let .setColor(metric, color):
            color.save(for: metric.widgetModule)
            statusItems.setColor(color, for: metric)
            settings?.update(settingsModel)
            return
        case let .setProcessLimit(metric, count):
            preferences.setProcessLimit(count, for: metric)
            popups.setProcessLimit(count, for: metric)
        case let .setCombinedRAMProcesses(combined): preferences.combinedRAMProcesses = combined
        case let .setProcessInterval(metric, interval): preferences.setProcessInterval(interval, for: metric)
        case let .selectInterface(interface):
            preferences.selectedInterface = interface
            loadNetworkConfiguration(forPopup: popups.isVisible(.network))
        case .resetNetworkTotals:
            Task {
                do { try await collector.resetTotals() }
                catch { NSAlert(error: error).runModal() }
            }
        }
        applyPreferences()
    }

    private func loadSensors() {
        guard inventoryTask == nil else { return }
        inventoryTask = Task {
            defer { inventoryTask = nil }
            do {
                let inventory = try await collector.sensorInventory(selected: preferences.selectedSensor)
                sensorChoices = inventory.map { SensorChoice(id: $0.key, name: $0.name) }
            } catch {
                sensorChoices = []
            }
            settings?.update(settingsModel)
        }
    }
}
