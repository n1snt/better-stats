import MonitoringCore
import SwiftUI

struct CombinedModuleSettings: View {
    @AppStorage(CombinedPreferences.Key.summary) private var summary = false
    @AppStorage(CombinedPreferences.Key.separator) private var separator = false
    @AppStorage(CombinedPreferences.Key.spacing) private var spacing = 0
    @AppStorage(CombinedPreferences.Key.modifier) private var savedModifier = ""
    @State private var order = CombinedPreferences().ordered(Metric.allCases)

    var body: some View {
        SettingsSection(title: "Combined menu bar item") {
            SettingsRow(title: "Normal click opens") {
                Picker("Normal click opens", selection: $summary) {
                    Text("Module details").tag(false)
                    Text("Combined summary").tag(true)
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: summary ? "Hold to open module details" : "Hold to open summary") {
                Picker("Alternate click modifier", selection: Binding(get: {
                    CombinedPreferences.Modifier(rawValue: savedModifier) ?? (summary ? .option : .off)
                }, set: { savedModifier = $0.rawValue })) {
                    ForEach(CombinedPreferences.Modifier.allCases, id: \.self) { Text($0.title).tag($0) }
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: "Module spacing") {
                Picker("Module spacing", selection: $spacing) {
                    Text("None").tag(0)
                    ForEach(1...8, id: \.self) { Text("\($0) pt").tag($0) }
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: "Show separator") {
                Toggle("Show separator", isOn: $separator).toggleStyle(.switch).labelsHidden()
            }
            Divider()
            DisclosureGroup("Module order") {
                ForEach(order, id: \.self) { metric in
                    SettingsRow(title: metric.rawValue) {
                        moveButton(metric, by: -1)
                        moveButton(metric, by: 1)
                    }
                }
            }
        }
        .onChange(of: summary) { _ in changed() }
        .onChange(of: savedModifier) { _ in changed() }
        .onChange(of: spacing) { _ in changed() }
        .onChange(of: separator) { _ in changed() }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification, object: UserDefaults.standard)) { _ in
            let saved = CombinedPreferences().ordered(Metric.allCases)
            if order != saved { order = saved }
        }
    }

    private func moveButton(_ metric: Metric, by step: Int) -> some View {
        let index = order.firstIndex(of: metric) ?? 0
        let title = "Move \(metric.rawValue) \(step < 0 ? "up" : "down")"
        return Button {
            order.swapAt(index, index + step)
            UserDefaults.standard.set(order.map(\.rawValue), forKey: CombinedPreferences.Key.order)
            changed()
        } label: { Image(systemName: step < 0 ? "chevron.up" : "chevron.down") }
        .accessibilityLabel(title).help(title).disabled(!order.indices.contains(index + step))
    }

    private func changed() { NotificationCenter.default.post(name: CombinedPreferences.changed, object: nil) }
}
