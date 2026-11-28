import MonitoringCore
import PopupUI
import SensorsFeature

/// Histories for explicitly charted rows. The selected sensor already has its own history.
struct SensorPopupCharts {
    private var histories: [String: PopupHistory] = [:]

    mutating func gap() {
        for key in histories.keys { histories[key]?.gap() }
    }

    mutating func record(_ sample: SensorsSample?, preferences: SensorModulePreferences, capacity: Int) {
        let wanted = preferences.charts.subtracting(preferences.hidden)
        histories = histories.filter { wanted.contains($0.key) }
        guard !wanted.isEmpty else { return }
        var missing = wanted
        for key in histories.keys { histories[key]?.resize(to: capacity) }
        for sensor in sample?.readings ?? [] where wanted.contains(sensor.key) {
            missing.remove(sensor.key)
            histories[sensor.key, default: PopupHistory(capacity: capacity)].record(.sensors(
                SensorsSample(selected: sensor, readings: [])))
        }
        for key in missing { histories[key]?.gap() }
    }

    func sections(_ sample: SensorsSample?, history: PopupHistory, units: PopupUnits,
                  preferences: SensorModulePreferences, showGroups: Bool) -> [PopupSection] {
        let visible = sample?.readings.filter { $0.inPopupInventory && !preferences.hidden.contains($0.key) } ?? []
        let filtered = SensorsSample(selected: sample?.selected, readings: visible)
        var sections = sensorSections(filtered, history: history, units: units, showGroups: showGroups)
        guard showGroups else { return sections }
        for sensor in visible where sensor.key != sample?.selected?.key && preferences.charts.contains(sensor.key) {
            guard let history = histories[sensor.key] else { continue }
            let chart = sensor.unit == .celsius
                ? history.chart(unit: " " + units.temperature.symbol, convert: units.degrees)
                : history.chart(unit: " " + sensor.unit.rawValue)
            sections.append(PopupSection(title: "\(sensor.name) history", chart: chart, visibilityTitle: sensor.unit.group))
        }
        return sections
    }
}
