import MonitoringCore
import SwiftUI

struct ModuleBehaviorSettings: View {
    let module: Metric
    let model: SettingsModel
    let send: (SettingsAction) -> Void

    var body: some View {
        if [.cpu, .gpu, .ram, .disk, .network, .sensors].contains(module) {
            SettingsSection(title: "Sampling") {
                intervalRow("Update interval", selected: model.intervals[module]) {
                    send(.setInterval(module, $0))
                }
                if (module == .cpu || module == .ram), let current = model.processIntervals[module] {
                    Divider()
                    intervalRow("Update interval for top processes", selected: current) {
                        send(.setProcessInterval(module, $0))
                    }
                }
            }
        }
        if let limit = model.processLimits[module] {
            processesSection(limit)
        }
        switch module {
        case .cpu, .ram: EmptyView()
        case .gpu: GPUModuleSettings()
        case .disk: DiskModuleSettings()
        case .battery: BatteryModuleSettings()
        case .bluetooth: BluetoothModuleSettings()
        case .clock: ClockModuleSettings()
        case .network:
            networkSection
            NetworkModuleSettings()
        case .sensors:
            sensorRow
            SensorsModuleSettings(groups: Dictionary(grouping: model.sensors, by: \.group))
        }
    }

    private func processesSection(_ limit: Int) -> some View {
        let counts = [0, 3, 5, 8, 10, 15]
        return SettingsSection(title: "Top processes") {
            if module == .ram {
                SettingsRow(title: "Combined processes") {
                    Toggle("Combined processes", isOn: Binding(
                        get: { model.combinedRAMProcesses }, set: { send(.setCombinedRAMProcesses($0)) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                Divider()
            }
            SettingsRow(title: "Number of top processes") {
                Menu(counts.contains(limit) ? "\(limit)" : "\(limit) (unsupported)") {
                    ForEach(counts, id: \.self) { count in
                        Button { send(.setProcessLimit(module, count)) } label: {
                            choice("\(count)", selected: count == limit)
                        }
                    }
                }
                .fixedSize()
                .accessibilityLabel("Number of top processes")
                .accessibilityValue("\(limit)")
            }
        }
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
        let interfaces = Set(model.networkInterfaces.filter { !$0.isEmpty }).sorted()
        let selected = model.selectedInterface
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
        guard let id = model.selectedSensorID else { return "Choose…" }
        return model.sensors.first { $0.id == id }?.name ?? "\(id) (unavailable)"
    }

    @ViewBuilder private var sensorRow: some View {
        SettingsSection(title: "Sensor selection") {
            SettingsRow(title: "Sensor to show") {
                if model.sensors.isEmpty {
                    Text(model.selectedSensorID == nil ? "No sensors available" : sensorTitle)
                        .foregroundColor(.secondary)
                } else {
                    Menu(sensorTitle) {
                        ForEach(model.sensors) { sensor in
                            Button { send(.selectSensor(sensor.id)) } label: {
                                choice(sensor.name, selected: sensor.id == model.selectedSensorID)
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
