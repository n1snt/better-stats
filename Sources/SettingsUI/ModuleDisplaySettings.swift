import MonitoringCore
import StatsUI
import SwiftUI

struct ModuleDisplaySettings: View {
    let module: Metric
    let model: SettingsModel
    let send: (SettingsAction) -> Void
    private let processCounts = [0, 3, 5, 8, 10, 15]

    var body: some View {
        if let widget = WidgetModule(rawValue: module.rawValue) {
            let styles = widget.styles
            let current = model.styles[module].flatMap { styles.contains($0) ? $0 : nil } ?? widget.defaultStyle
            let colors = WidgetColor.options(for: widget)
            let color = model.colors[module].flatMap { colors.contains($0) ? $0 : nil } ?? .automatic
            SettingsSection(title: "Menu bar widget") {
                SettingsRow(title: "Style") {
                    Picker("Menu bar widget", selection: Binding(
                        get: { current }, set: { send(.setStyle(module, $0)) })) {
                        ForEach(styles, id: \.self) { Text($0.settingsTitle).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                Divider()
                SettingsRow(title: "Color") {
                    Menu(color.title) {
                        Picker("Menu bar widget color", selection: Binding(
                            get: { color }, set: { if $0 != color { send(.setColor(module, $0)) } })) {
                            ForEach(colors, id: \.self) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.inline)
                    }
                    .fixedSize()
                    .accessibilityLabel("Menu bar widget color")
                    .accessibilityValue(color.title)
                }
            }
        }
        if module != .sensors, let limit = model.processLimits[module] {
            SettingsSection(title: "Top processes") {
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
                    Menu(processCounts.contains(limit) ? "\(limit)" : "\(limit) (unsupported)") {
                        ForEach(processCounts, id: \.self) { count in
                            Button { send(.setProcessLimit(module, count)) } label: {
                                if limit == count { Label("\(count)", systemImage: "checkmark") } else { Text("\(count)") }
                            }
                        }
                    }
                    .fixedSize()
                    .accessibilityLabel("Number of top processes")
                    .accessibilityValue("\(limit)")
                }
            }
        }
    }
}

private extension MenuBarStyle {
    var settingsTitle: String {
        switch self {
        case .mini: "Mini"
        case .speed: "Speed"
        case .stack: "Sensors"
        case .lineChart: "Line chart"
        case .label: "Label"
        case .icon: "Icon"
        }
    }
}
