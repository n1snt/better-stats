import MonitoringCore
import SwiftUI

struct ModuleOverview: View {
    let module: Metric
    let enabled: Bool
    let paused: Bool
    let previewExpanded: Bool
    let togglePreview: () -> Void
    let setEnabled: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ModuleTile(module: module, size: 26)
            Text(module.rawValue)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if module.hasSettingsPreview {
                Button(action: togglePreview) {
                    Label(previewExpanded ? "Hide live preview" : "Show live preview",
                          systemImage: previewExpanded ? "eye.slash" : "eye")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .disabled(!enabled || paused)
                .help(previewExpanded ? "Return to settings" : "Show live preview")
            }
            Toggle("Enable \(module.rawValue)", isOn: Binding(get: { enabled }, set: { setEnabled($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel("Enable \(module.rawValue)")
                .accessibilityIdentifier("moduleEnabled")
        }
    }
}
