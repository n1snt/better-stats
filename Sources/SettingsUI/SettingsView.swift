import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: WindowState
    let send: (SettingsAction) -> Void

    var body: some View {
        switch state.page {
        case .dashboard: DashboardView()
        case .general: GeneralSettingsView(model: state.model, send: send)
        case let .module(module): ModuleDetail(module: module, model: state.model, send: send)
        }
    }
}
