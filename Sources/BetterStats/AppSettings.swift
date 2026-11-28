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

    var activeWidgetStyles: [Metric: [MenuBarStyle]] {
        let legacy = widgetStyles
        return Dictionary(uniqueKeysWithValues: Metric.allCases.map { metric in
            let keys = UserDefaults.standard.stringArray(forKey: "\(metric.rawValue)_activeStyles") ?? []
            var styles: [MenuBarStyle] = []
            for key in keys {
                if let style = MenuBarStyle(rawValue: key), metric.widgetModule.styles.contains(style), !styles.contains(style) {
                    styles.append(style)
                }
            }
            return (metric, styles.isEmpty ? [legacy[metric] ?? metric.widgetModule.defaultStyle] : styles)
        })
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
            processLimits: Dictionary(uniqueKeysWithValues: [Metric.cpu, .ram, .network].map {
                ($0, preferences.processLimit(for: $0))
            }),
            combinedRAMProcesses: preferences.combinedRAMProcesses,
            networkInterfaces: interfaces,
            selectedInterface: preferences.selectedInterface,
            processIntervals: [.cpu: preferences.processInterval(for: .cpu), .ram: preferences.processInterval(for: .ram)],
            colors: widgetColors,
            general: generalSettingsModel,
            activeStyles: activeWidgetStyles,
            notifications: alerts.notificationSettings
        )
    }

    func showSettings(_ metric: Metric?) {
        if settings == nil {
            settings = SettingsWindow(model: settingsModel, onSelectModule: { [weak self] module in
                if module == .sensors { self?.loadSensors() }
                if module == .network { self?.loadNetworkConfiguration(forPopup: false) }
            }, cachedPreview: { [weak self] metric in
                guard let self else { return nil }
                return popups.preview(latest[metric])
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
        case let .setNotification(metric, setting): alerts.set(metric, setting: setting)
        case let .setStyle(metric, style):
            handle(.setActiveStyles(metric, [style]))
            return
        case let .setActiveStyles(metric, styles):
            guard let first = styles.first, Set(styles).count == styles.count,
                  styles.allSatisfy(metric.widgetModule.styles.contains) else { return }
            UserDefaults.standard.set(first.rawValue, forKey: "\(metric.rawValue)_widget")
            UserDefaults.standard.set(styles.map(\.rawValue), forKey: "\(metric.rawValue)_activeStyles")
        case let .setColor(metric, color):
            color.save(for: metric.widgetModule)
            statusItems.setColor(color, for: metric)
            settings?.update(settingsModel)
            return
        case let .setProcessLimit(metric, count):
            preferences.setProcessLimit(count, for: metric)
            if metric == .cpu || metric == .ram { popups.setProcessLimit(count, for: metric) }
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

    func loadSensors() {
        inventoryTask?.cancel()
        inventoryTask = Task {
            defer { if !Task.isCancelled { inventoryTask = nil } }
            do {
                let inventory = try await collector.sensorInventory()
                guard !Task.isCancelled else { return }
                alerts.setSensorInventory(inventory)
                sensorChoices = inventory.map { SensorChoice(id: $0.key, name: $0.name, group: $0.unit.group) }
            } catch {
                guard !Task.isCancelled else { return }
                sensorChoices = []
            }
            settings?.update(settingsModel)
        }
    }
}
