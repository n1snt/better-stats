import MonitoringCore
import SwiftUI

public struct BatteryModuleSettings: View {
    @AppStorage("Battery_processes") private var processCount = 8
    @AppStorage("Battery_timeFormat") private var timeFormat = "short"
    @AppStorage("Battery_textWidgetValue") private var template = "$battery.power"
    public init() {}

    public var body: some View {
        SettingsSection(title: "Battery") {
            SettingsRow(title: "Number of top processes") {
                Picker("Number of top processes", selection: $processCount) {
                    ForEach(BatteryPreferences.processCounts, id: \.self) { Text(String($0)).tag($0) }
                }.labelsHidden().fixedSize()
            }
            Divider()
            SettingsRow(title: "Time format") {
                Picker("Time format", selection: $timeFormat) {
                    Text("Short").tag("short")
                    Text("Long").tag("long")
                }.labelsHidden().fixedSize()
            }
        }
        SettingsSection(title: "Text widget") {
            SettingsRow(title: "Display text") {
                TextField("$battery.power", text: Binding(get: { template }, set: {
                    if BatteryPreferences.validates(key: "Battery_textWidgetValue", value: $0) == true { template = $0 }
                }))
                .frame(maxWidth: 250)
                .accessibilityLabel("Battery text widget format")
                .help("For example: $battery.level — $battery.status ($time.remaining)")
            }
        }
        .onChange(of: template) { _ in changed() }
        .onChange(of: processCount) { _ in changed() }
        .onChange(of: timeFormat) { _ in changed() }
    }
    private func changed() { NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.battery) }
}
