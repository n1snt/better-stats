import MonitoringCore
import SwiftUI

struct PopupSectionVisibilitySettings: View {
    let module: Metric
    @State private var hidden: Set<String>

    init(module: Metric) {
        self.module = module
        _hidden = State(initialValue: module.hiddenPopupSections())
    }

    var body: some View {
        SettingsSection(title: "Visible sections") {
            ForEach(module.popupSections, id: \.self) { title in
                if title != module.popupSections.first { Divider() }
                SettingsRow(title: title) {
                    Toggle(title, isOn: Binding(get: { !hidden.contains(title) }, set: { visible in
                        var next = hidden
                        if visible { next.remove(title) } else { next.insert(title) }
                        save(next)
                    }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                if module == .clock, title == "Calendar", !hidden.contains(title) { ClockWeekNumberRow() }
            }
            Divider()
            HStack {
                Text("Some sections require a reading from your Mac.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Show all") { save([]) }.disabled(hidden.isEmpty)
                    .accessibilityLabel("Show all \(module.rawValue) popup sections")
            }
            .padding(.vertical, 7)
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            hidden = module.hiddenPopupSections()
        }
    }

    private func save(_ next: Set<String>) {
        hidden = next
        UserDefaults.standard.set(next.sorted(), forKey: module.hiddenSectionsKey)
        NotificationCenter.default.post(name: .modulePreferencesChanged, object: module)
    }
}
