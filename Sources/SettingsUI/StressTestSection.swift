import SwiftUI

struct StressTestSection: View {
    @StateObject private var session = StressTestSession()

    var body: some View {
        SettingsSection(title: "Stress tests") {
            ForEach(StressTestTarget.allCases, id: \.self) { target in
                if target != .efficiency { Divider() }
                SettingsRow(title: target.rawValue) {
                    let running = session.active == target
                    Button(running ? "Stop" : "Run") {
                        if running { session.stop() } else { session.start(target) }
                    }
                    .disabled(session.active != nil && !running)
                    .accessibilityLabel("\(running ? "Stop" : "Run") \(target.rawValue) stress test")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Each test runs for up to \(StressTestBudget.seconds) seconds. CPU tests request low or high priority; macOS chooses the cores. On Intel, only the priority differs.")
                if let error = session.failure { Text(error) }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        }
        .background(StressTestWindowAnchor(session: session))
        .onDisappear { session.stop() }
    }
}

private struct StressTestWindowAnchor: NSViewRepresentable {
    let session: StressTestSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        session.anchor = view
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
