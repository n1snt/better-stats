import AppKit
import MonitoringCore
import SwiftUI

@MainActor
final class CombinedSummaryPopover: NSPopover {
    struct Row: Identifiable, Equatable {
        let id: Metric
        var value: String
    }
    final class Model: ObservableObject {
        @Published var rows: [Row] = []
    }
    let model = Model()

    init(rows: [Row], open: @escaping (Metric) -> Void) {
        super.init()
        model.rows = rows
        behavior = .transient
        animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let controller = NSHostingController(rootView: SummaryView(model: model, open: open))
        contentViewController = controller
        contentSize = controller.view.fittingSize
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func update(_ metric: Metric, value: String) {
        guard let i = model.rows.firstIndex(where: { $0.id == metric }), model.rows[i].value != value else { return }
        model.rows[i].value = value
    }

    private struct SummaryView: View {
        @ObservedObject var model: Model
        let open: (Metric) -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Text("Combined summary").font(.headline).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 6).padding(.bottom, 4)
                ForEach(model.rows) { row in
                    Button { open(row.id) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(row.id.rawValue)
                            Spacer(minLength: 6)
                            Text(row.value).monospacedDigit().foregroundStyle(.secondary)
                                .multilineTextAlignment(.trailing).lineLimit(2).help(row.value)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 4).padding(.horizontal, 6).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row.id.rawValue).accessibilityValue(row.value)
                    .accessibilityHint("Open module details")
                }
            }
            .padding(12).frame(width: 320)
        }
    }
}
