import MonitoringCore
import SwiftUI

public struct ClockModuleSettings: View {
    @AppStorage(ClockPreferences.listKey) private var data: Data?
    @AppStorage(ClockPreferences.ntpKey) private var sync = false
    @State private var editor: SavedClock?

    public init() {}

    public var body: some View {
        SettingsSection(title: "Menu bar clocks") {
            if let clocks = data.map(ClockPreferences.decode) ?? [.local] {
                ForEach(clocks) { clock in
                    HStack {
                        Toggle("Show \(clock.name) in menu bar", isOn: Binding(get: { clock.enabled }, set: { enabled in
                            save(clocks.map { var c = $0; if c.id == clock.id { c.enabled = enabled }; return c })
                        })).labelsHidden()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(clock.name).lineLimit(1)
                            Text(clock.tz == "local" ? "Local time zone" : clock.tz).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ClockOrderButtons(id: clock.id, clocks: clocks, save: save)
                        Button("Edit…") { editor = clock }
                        Button {
                            save(clocks.filter { $0.id != clock.id })
                        } label: { Image(systemName: "minus") }.accessibilityLabel("Delete \(clock.name)")
                    }
                    .padding(.vertical, 5)
                    Divider()
                }
                SettingsRow(title: "\(clocks.count) configured") {
                    Button("Add clock…") {
                        editor = SavedClock(name: "Clock \(clocks.count + 1)", popupIndex: clocks.count)
                    }.disabled(clocks.count >= ClockPreferences.limit)
                }
                .sheet(item: $editor) { clock in
                    ClockEditor(initial: clock) { updated in
                        if let index = clocks.firstIndex(where: { $0.id == updated.id }) {
                            var list = clocks
                            list[index] = updated
                            save(list)
                        } else { save(clocks + [updated]) }
                    }
                }
            } else {
                SettingsRow(title: "Saved clocks could not be read") {
                    Button("Restore local clock") { data = nil }
                }
            }
        }
        .onChange(of: data) { _ in clockPreferencesChanged() }
        SettingsSection(title: "Time source") {
            Toggle("Sync with NTP server", isOn: $sync).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 5)
            Text("Uses pool.ntp.org for these clocks only. Your Mac’s time is not changed.")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 6)
        }
        .onChange(of: sync) { _ in clockPreferencesChanged() }
    }

    private func save(_ clocks: [SavedClock]) {
        // Compact gaps after deletion so a newly added clock goes last in the popup.
        let order = Dictionary(uniqueKeysWithValues: clocks.sorted { $0.popupIndex < $1.popupIndex }.enumerated().map { ($1.id, $0) })
        let compact = clocks.map { var c = $0; c.popupIndex = order[c.id] ?? c.popupIndex; return c }
        if let encoded = try? JSONEncoder().encode(compact) { data = encoded }
    }
}

func clockPreferencesChanged() {
    NotificationCenter.default.post(name: .modulePreferencesChanged, object: Metric.clock)
}

struct ClockOrderButtons: View {
    let id: UUID
    let clocks: [SavedClock]
    let save: ([SavedClock]) -> Void
    var body: some View {
        if let index = clocks.firstIndex(where: { $0.id == id }) {
            ForEach([-1, 1], id: \.self) { delta in
                Button {
                    var list = clocks
                    list.swapAt(index, index + delta)
                    save(list)
                } label: { Image(systemName: delta == -1 ? "chevron.up" : "chevron.down") }
                .disabled(!clocks.indices.contains(index + delta))
                .accessibilityLabel("Move \(clocks[index].name) \(delta == -1 ? "up" : "down")")
            }
        }
    }
}
