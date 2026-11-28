import MonitoringCore
import SwiftUI

struct SettingsSidebar: View {
    let module: Metric
    let paused: Bool
    let select: (Metric) -> Void
    let togglePause: () -> Void
    let quit: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            List(selection: Binding<Metric?>(get: { module }, set: { if let id = $0 { select(id) } })) {
                ForEach(Metric.allCases, id: \.self) { module in
                    HStack(spacing: 10) {
                        ModuleTile(module: module, size: 22)
                        Text(module.rawValue)
                    }
                    .frame(minHeight: 38)
                    .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                    .help("Open \(module.rawValue) settings")
                    .tag(module)
                }
            }
            .listStyle(.sidebar)
            Divider()
            VStack(spacing: 8) {
                Group {
                    if #available(macOS 26.0, *), !reduceTransparency {
                        pauseButton.buttonStyle(.glass)
                    } else {
                        pauseButton.buttonStyle(.bordered)
                    }
                }
                Button(action: quit) {
                    Label("Quit Better Stats", systemImage: "power")
                        .frame(minHeight: 24)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityLabel("Quit Better Stats")
            }
            .padding(14)
        }
    }

    private var pauseButton: some View {
        let title = paused ? "Resume monitoring" : "Pause monitoring"
        return Button(action: togglePause) {
            Label(title, systemImage: paused ? "play.fill" : "pause.fill")
        }
        .accessibilityLabel(title)
        .help(title)
    }
}
