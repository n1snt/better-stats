import MonitoringCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: WindowState
    let send: (SettingsAction) -> Void

    var body: some View {
        switch state.page {
        case .dashboard: DashboardView()
        case .general: GeneralSettingsView(model: state.model, send: send)
        case let .module(module): moduleSettings(module)
        }
    }

    private func moduleSettings(_ module: Metric) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ModuleOverview(module: module, enabled: state.model.enabled.contains(module)) {
                    send(.setEnabled(module, $0))
                }
                ModuleDisplaySettings(module: module, model: state.model, send: send)
                SettingsSection(title: "Sampling") {
                    intervalRow("Update interval", selected: state.model.intervals[module]) {
                        send(.setInterval(module, $0))
                    }
                    if (module == .cpu || module == .ram), let current = state.model.processIntervals[module] {
                        Divider()
                        intervalRow("Update interval for top processes", selected: current) {
                            send(.setProcessInterval(module, $0))
                        }
                    }
                }
                if module == .network { networkSection }
                if module == .sensors { sensorRow }
                if (module == .cpu || module == .ram), let alert = state.model.alerts[module] {
                    UtilizationAlertRow(title: module == .cpu ? "Total load" : "Usage", alert: alert) {
                        send(.setAlertThreshold(module, percent: $0))
                    }
                    .id(module)
                }
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .id(module)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func intervalRow(_ title: String, selected: SampleInterval?,
                             change: @escaping (SampleInterval) -> Void) -> some View {
        let value = selected.map { "\($0.rawValue) sec" } ?? "Choose…"
        return SettingsRow(title: title) {
            Menu(value) {
                ForEach(SampleInterval.allCases, id: \.self) { interval in
                    Button { change(interval) } label: {
                        choice("\(interval.rawValue) sec", selected: interval == selected)
                    }
                }
            }
            .fixedSize()
            .accessibilityLabel(title)
            .accessibilityValue(value)
        }
    }

    private var networkSection: some View {
        let interfaces = Set(state.model.networkInterfaces.filter { !$0.isEmpty }).sorted()
        let selected = state.model.selectedInterface
        return SettingsSection(title: "Network") {
            SettingsRow(title: "Network interface") {
                Picker("Network interface", selection: Binding(
                    get: { selected }, set: { send(.selectInterface($0)) })) {
                    Text("Autodetection").tag(nil as String?)
                    if let selected, !interfaces.contains(selected) {
                        Text("\(selected) (unavailable)").tag(Optional(selected))
                    }
                    ForEach(interfaces, id: \.self) { name in Text(name).tag(Optional(name)) }
                }
                .labelsHidden()
                .fixedSize()
            }
            Divider()
            SettingsRow(title: "Total data usage") {
                Button("Reset totals") { send(.resetNetworkTotals) }
            }
        }
    }

    private var sensorTitle: String {
        guard let id = state.model.selectedSensorID else { return "Choose…" }
        return state.model.sensors.first { $0.id == id }?.name ?? "\(id) (unavailable)"
    }

    @ViewBuilder private var sensorRow: some View {
        SettingsSection(title: "Sensor selection") {
            SettingsRow(title: "Sensor to show") {
                if state.model.sensors.isEmpty {
                    Text(state.model.selectedSensorID == nil ? "No sensors available" : sensorTitle)
                        .foregroundColor(.secondary)
                } else {
                    Menu(sensorTitle) {
                        ForEach(state.model.sensors) { sensor in
                            Button { send(.selectSensor(sensor.id)) } label: {
                                choice(sensor.name, selected: sensor.id == state.model.selectedSensorID)
                            }
                        }
                    }
                    .frame(maxWidth: 240)
                    .accessibilityLabel("Sensor to show")
                    .accessibilityValue(sensorTitle)
                }
            }
        }
    }

    @ViewBuilder private func choice(_ title: String, selected: Bool) -> some View {
        if selected { Label(title, systemImage: "checkmark") } else { Text(title) }
    }
}
