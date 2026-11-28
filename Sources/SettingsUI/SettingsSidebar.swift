import MonitoringCore
import SwiftUI

struct SettingsSidebar: View {
    @ObservedObject var state: WindowState
    let select: (SettingsPage) -> Void
    let send: (SettingsAction) -> Void
    let openURL: (URL) -> Void
    let quit: () -> Void
    private static let repository = URL(string: "https://github.com/n1snt/better-stats")!

    var body: some View {
        VStack(spacing: 0) {
            List(selection: Binding<SettingsPage?>(get: { state.page == .general ? nil : state.page }, set: {
                // AppKit may deliver selection while the table is still updating.
                if let page = $0, page != state.page { DispatchQueue.main.async { select(page) } }
            })) {
                row("Dashboard", page: .dashboard) {
                    Image(systemName: "circle.grid.3x3.fill")
                        .font(.system(size: 18))
                        .frame(width: 22)
                        .accessibilityHidden(true)
                }
                ForEach(Metric.allCases, id: \.self) { module in
                    row(module.rawValue, page: .module(module)) {
                        ModuleTile(module: module, size: 22)
                    }
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack(spacing: 0) {
                action("General Settings", "gearshape", "Open General Settings (⌘,)", selected: state.page == .general) {
                    select(.general)
                }
                .keyboardShortcut(",", modifiers: .command)
                action("Support Better Stats", "heart.fill", "Star Better Stats on GitHub") {
                    openURL(Self.repository)
                }
                action("Report a bug", "ladybug", "Report a Better Stats issue on GitHub") {
                    openURL(Self.repository.appendingPathComponent("issues/new/choose"))
                }
                let paused = state.model.paused
                let title = paused ? "Resume monitoring" : "Pause monitoring"
                action(title, paused ? "play.fill" : "pause.fill", title) { send(.setPaused(!paused)) }
                action("Quit Better Stats", "power", "Quit Better Stats (⌘Q)", perform: quit)
                    .keyboardShortcut("q", modifiers: .command)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
        }
    }

    private func row(_ title: String, page: SettingsPage, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 10) {
            icon()
            Text(title)
        }
            .frame(minHeight: 38)
            .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
            .help(page == .dashboard ? "Open Dashboard" : "Open \(title) settings")
            .tag(page)
    }

    private func action(_ title: String, _ symbol: String, _ help: String, selected: Bool = false,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(selected ? Color.accentColor : .secondary)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(help)
    }
}
