import MonitoringCore
import SwiftUI

struct ModuleOverview: View {
    let module: Metric
    let enabled: Bool
    let setEnabled: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ModuleTile(module: module, size: 26)
            Text(module.rawValue)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Toggle("Enable \(module.rawValue)", isOn: Binding(get: { enabled }, set: { setEnabled($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel("Enable \(module.rawValue)")
                .accessibilityIdentifier("moduleEnabled")
        }
    }
}
