import MonitoringCore
import SwiftUI

struct SensorsModuleSettings: View {
    var groups: [String: [SensorChoice]] = [:]
    var popup = false
    @AppStorage("Sensors_unknown") private var unknown = false
    @AppStorage("Sensors_hid") private var hid = false
    @AppStorage("Sensors_fanValue") private var menuFan = "percentage"
    @AppStorage("Sensors_popup_fanValue") private var popupFan = "percentage"

    var body: some View {
        if !popup {
            SettingsSection(title: "Discovery") {
                sensorSwitch("Show unknown sensors", selection: changed($unknown, discovery: true))
                #if arch(arm64)
                Divider()
                sensorSwitch("HID sensors", selection: changed($hid, discovery: true))
                #endif
            }
        }
        SettingsSection(title: "Fan display") {
            SettingsRow(title: "Fan value") {
                Picker("Fan value", selection: changed(popup ? $popupFan : $menuFan)) {
                    Text("Percentage").tag("percentage")
                    Text("RPM").tag("rpm")
                }.labelsHidden().fixedSize()
            }
            if !popup {
                Text("Fan speeds are read-only. Better Stats does not install a fan-control helper.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 6)
            }
        }
        if !popup { SensorStackOrderSettings(sensors: groups.values.flatMap { $0 }) }
        ForEach(["Fans", "Temperature", "Current", "Voltage", "Power", "Energy"], id: \.self) { group in
            if let sensors = groups[group], !sensors.isEmpty {
                SettingsSection(title: group) {
                    ForEach(sensors) { sensor in
                        if sensor.id != sensors.first?.id { Divider() }
                        SensorSettingRow(sensor: sensor, popup: popup)
                    }
                }
            }
        }
    }

    private func changed<T>(_ binding: Binding<T>, discovery: Bool = false) -> Binding<T> {
        Binding(get: { binding.wrappedValue }, set: { value in
            binding.wrappedValue = value
            NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.sensors,
                                            userInfo: discovery ? ["reloadSensorInventory": true] : nil)
        })
    }

    private func sensorSwitch(_ title: String, selection: Binding<Bool>) -> some View {
        SettingsRow(title: title) {
            Toggle(title, isOn: selection).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct SensorSettingRow: View {
    let sensor: SensorChoice
    let popup: Bool
    @AppStorage private var enabled: Bool
    @AppStorage private var chart: Bool

    init(sensor: SensorChoice, popup: Bool) {
        self.sensor = sensor
        self.popup = popup
        _enabled = AppStorage(wrappedValue: popup, (popup ? SensorModulePreferences.Role.popup : .stack).key(sensor.id))
        _chart = AppStorage(wrappedValue: false, SensorModulePreferences.Role.chart.key(sensor.id))
    }

    var body: some View {
        SettingsRow(title: sensor.name) {
            if popup {
                Toggle("Chart", isOn: changed($chart))
                    .toggleStyle(.checkbox)
                    .accessibilityLabel("Show \(sensor.name) history")
                    .disabled(!enabled)
            }
            Toggle(popup ? "Show \(sensor.name) in popup" : "Show \(sensor.name) in stack", isOn: Binding(
                get: { enabled }, set: { value in
                    if popup { enabled = value }
                    else { SensorModulePreferences.setStackEnabled(value, id: sensor.id) }
                    NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.sensors)
                }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    private func changed(_ binding: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { binding.wrappedValue }, set: { value in
            binding.wrappedValue = value
            NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.sensors)
        })
    }
}
