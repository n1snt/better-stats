import MonitoringCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: WindowState
    let select: (Metric) -> Void
    let send: (SettingsAction) -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: Binding<Metric?>(get: { state.module }, set: { if let id = $0 { select(id) } })) {
                    ForEach(Metric.allCases, id: \.self) { module in
                        Label(module.rawValue, systemImage: symbol(module))
                            .frame(minHeight: 24)
                            .tag(module)
                    }
                }
                .listStyle(.sidebar)
                Button {
                    send(.setPaused(!state.model.paused))
                } label: {
                    Label(state.model.paused ? "Resume monitoring" : "Pause monitoring",
                          systemImage: state.model.paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(.borderless)
                .padding(.vertical, 12)
            }
            .frame(width: 180)
            .background(.regularMaterial)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ModuleDisplaySettings(module: state.module, model: state.model, send: send)
                    GroupBox {
                        VStack {
                            let module = state.module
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
                        .padding(6)
                    }
                    if state.module == .network { networkSection }
                    if state.module == .sensors { sensorRow }
                    if (state.module == .cpu || state.module == .ram), let alert = state.model.alerts[state.module] {
                        let module = state.module
                        UtilizationAlertRow(title: module == .cpu ? "Total load" : "Usage", alert: alert) {
                            send(.setAlertThreshold(module, percent: $0))
                        }
                        .id(module)
                    }
                }
                .padding(14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func intervalRow(_ title: String, selected: SampleInterval?,
                             change: @escaping (SampleInterval) -> Void) -> some View {
        let value = selected.map { "\($0.rawValue) sec" } ?? "Choose…"
        return HStack {
            Text(title)
            Spacer()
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
        return GroupBox {
            VStack {
                HStack {
                    Text("Network interface")
                    Spacer()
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
                HStack {
                    Text("Total data usage")
                    Spacer()
                    Button("Reset totals") { send(.resetNetworkTotals) }
                }
            }
            .padding(6)
        }
    }

    private var sensorTitle: String {
        guard let id = state.model.selectedSensorID else { return "Choose…" }
        return state.model.sensors.first { $0.id == id }?.name ?? "\(id) (unavailable)"
    }

    @ViewBuilder private var sensorRow: some View {
        GroupBox {
            HStack {
                Text("Sensor to show")
                Spacer()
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
            .padding(6)
        }
    }

    @ViewBuilder private func choice(_ title: String, selected: Bool) -> some View {
        if selected { Label(title, systemImage: "checkmark") } else { Text(title) }
    }

    private func symbol(_ module: Metric) -> String {
        switch module {
        case .cpu: "cpu"
        case .ram: "memorychip"
        case .network: "network"
        case .sensors: "thermometer"
        }
    }
}
