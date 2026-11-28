import MonitoringCore
import SwiftUI

struct SensorStackOrderSettings: View {
    let sensors: [SensorChoice]
    @State private var order: [String] = []

    var body: some View {
        let names = Dictionary(uniqueKeysWithValues: sensors.map { ($0.id, $0.name) })
        SettingsSection(title: "Stack order") {
            if order.isEmpty {
                Text("Turn on sensors below to add them to the stack.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            }
            ForEach(Array(order.enumerated()), id: \.element) { index, id in
                if index != 0 { Divider() }
                let name = names[id] ?? "\(id) (unavailable)"
                SettingsRow(title: name) {
                    ForEach([-1, 1], id: \.self) { step in
                        let title = "Move \(name) \(step < 0 ? "up" : "down")"
                        Button {
                            if SensorModulePreferences.moveStackSensor(id, by: step) {
                                NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.sensors)
                            }
                        } label: { Image(systemName: step < 0 ? "chevron.up" : "chevron.down") }
                        .accessibilityLabel(title).help(title).disabled(!order.indices.contains(index + step))
                    }
                    if names[id] == nil {
                        Button {
                            SensorModulePreferences.setStackEnabled(false, id: id)
                            NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.sensors)
                        } label: { Image(systemName: "minus") }
                        .accessibilityLabel("Remove \(id) from stack")
                    }
                }
            }
        }
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: UserDefaults.standard)) { _ in reload() }
    }

    private func reload() {
        let saved = SensorModulePreferences().stack
        if order != saved { order = saved }
    }
}
