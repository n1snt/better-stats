import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: WindowState
    let togglePreview: () -> Void
    let send: (SettingsAction) -> Void

    var body: some View {
        switch state.page {
        case .dashboard: DashboardView()
        case .general: GeneralSettingsView(model: state.model, send: send)
        case let .module(module):
            ModuleDetail(module: module, model: state.model, preview: state.preview,
                         previewExpanded: state.previewExpanded, togglePreview: togglePreview, send: send)
        }
    }
}
