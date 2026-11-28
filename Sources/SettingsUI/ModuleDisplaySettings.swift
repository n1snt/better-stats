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
            GroupBox {
                HStack {
                    Text("Menu bar widget")
                    Spacer()
                    Picker("Menu bar widget", selection: Binding(
                        get: { current }, set: { send(.setStyle(module, $0)) })) {
                        ForEach(styles, id: \.self) { Text($0.settingsTitle).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(6)
            }
        }
        if module != .sensors, let limit = model.processLimits[module] {
            GroupBox {
                VStack {
                    if module == .ram {
                        HStack {
                            Text("Combined processes")
                            Spacer()
                            Toggle("Combined processes", isOn: Binding(
                                get: { model.combinedRAMProcesses }, set: { send(.setCombinedRAMProcesses($0)) }))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                        }
                        Divider()
                    }
                    HStack {
                        Text("Number of top processes")
                        Spacer()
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
                .padding(6)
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
