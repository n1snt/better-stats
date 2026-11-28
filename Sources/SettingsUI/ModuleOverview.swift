import MonitoringCore
import SwiftUI

struct ModuleOverview: View {
    let module: Metric
    let enabled: Bool
    let setEnabled: (Bool) -> Void

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 5) {
                    ModuleTile(module: module, size: 44)
                        .padding(.bottom, 3)
                    Text(module.rawValue)
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Text(module.settingsIdentity.description)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                Divider()
                Toggle(isOn: Binding(get: { enabled }, set: { setEnabled($0) })) {
                    Text("Enable \(module.rawValue)")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .accessibilityLabel("Enable \(module.rawValue)")
                .frame(minHeight: 36)
            }
            .padding(.horizontal, 8)
        }
    }
}
