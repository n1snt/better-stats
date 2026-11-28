import MonitoringCore
import SwiftUI

struct ModuleDetail: View {
    let module: Metric
    let model: SettingsModel
    let preview: ModulePreviewContent
    let previewExpanded: Bool
    let togglePreview: () -> Void
    let send: (SettingsAction) -> Void
    @State private var tab = ModuleTab.module

    var body: some View {
        let tabs = ModuleTab.available(for: module)
        let selection = tabs.contains(tab) ? tab : .module
        VStack(spacing: 10) {
            ModuleOverview(module: module, enabled: model.enabled.contains(module), paused: model.paused,
                           previewExpanded: previewExpanded, togglePreview: togglePreview) { send(.setEnabled(module, $0)) }
            if previewExpanded {
                ModuleLivePreview(content: preview)
            } else {
                settings(tabs: tabs, selection: selection)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 18)
        .onChange(of: module) { _ in tab = selection }
    }

    @ViewBuilder private func settings(tabs: [ModuleTab], selection: ModuleTab) -> some View {
        ModuleWidgetStrip(module: module, model: model, send: send)
        ModuleTabPicker(tabs: tabs, selection: selection) { tab = $0 }
            .id(tabs)
            .fixedSize(horizontal: false, vertical: true)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch selection {
                case .module: ModuleBehaviorSettings(module: module, model: model, send: send)
                case .widgets: ModuleDisplaySettings(module: module, model: model, send: send)
                case .popup:
                    ModulePopupSettings(module: module)
                    if module == .clock { ClockPopupSettings() }
                    if module == .sensors { SensorsModuleSettings(groups: Dictionary(grouping: model.sensors, by: \.group), popup: true) }
                case .notifications: ModuleNotificationSettings(module: module, model: model, send: send)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 12)
        }
        .id("\(module.rawValue).\(selection.rawValue)")
    }
}
