import MonitoringCore
import PopupUI
import SwiftUI

extension Metric {
    var hasSettingsPreview: Bool { [.cpu, .gpu, .ram, .disk, .network].contains(self) }
}

@MainActor final class ModulePreviewContent: ObservableObject {
    @Published var sections: [PopupSection]?
}

struct ModuleLivePreview: View {
    @ObservedObject var content: ModulePreviewContent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let sections = content.sections {
                    ForEach(sections.indices, id: \.self) { index in
                        let section = sections[index]
                        SettingsSection(title: section.title) {
                            if let chart = section.chart {
                                PreviewChart(chart: chart, title: section.title).frame(height: 58)
                            }
                            ForEach(section.rows.indices, id: \.self) { index in
                                let row = section.rows[index]
                                SettingsRow(title: row.label) {
                                    Text(row.value ?? "Unavailable").monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } else {
                    Text("Waiting for a reading…").foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 12)
        }
        .accessibilityLabel("Live preview")
    }
}

private struct PreviewChart: NSViewRepresentable {
    let chart: PopupChart
    let title: String
    func makeNSView(context: Context) -> HistoryView { HistoryView(frame: .zero) }
    func updateNSView(_ view: HistoryView, context: Context) { view.update(chart, title: title) }
}
