import MonitoringCore
import SwiftUI

public struct ClockPopupSettings: View {
    @AppStorage(ClockPreferences.listKey) private var data: Data?

    public init() {}

    public var body: some View {
        SettingsSection(title: "Popup clocks") {
            if let clocks = data.map(ClockPreferences.decode) ?? [.local] {
                let ordered = clocks.sorted { $0.popupIndex < $1.popupIndex }
                ForEach(ordered) { clock in
                    HStack {
                        Toggle(clock.name, isOn: Binding(get: { clock.popupState }, set: { visible in
                            let updated = clocks.map { var c = $0; if c.id == clock.id { c.popupState = visible }; return c }
                            if let encoded = try? JSONEncoder().encode(updated) { data = encoded }
                        }))
                        Spacer()
                        ClockOrderButtons(id: clock.id, clocks: ordered) { list in
                            let order = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($1.id, $0) })
                            let updated = clocks.map { var c = $0; c.popupIndex = order[c.id] ?? c.popupIndex; return c }
                            if let encoded = try? JSONEncoder().encode(updated) { data = encoded }
                        }
                    }.frame(minHeight: 32)
                }
                if clocks.isEmpty { Text("Add a clock in Module settings.").foregroundStyle(.secondary) }
            } else { Text("Saved clocks could not be read.").foregroundStyle(.secondary) }
        }
        .onChange(of: data) { _ in clockPreferencesChanged() }
    }
}

struct ClockWeekNumberRow: View {
    @AppStorage(ClockPreferences.weeksKey) private var weeks = false

    var body: some View {
        SettingsRow(title: "Show week numbers") {
            Toggle("Show week numbers", isOn: $weeks).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }.padding(.leading, 12)
        .onChange(of: weeks) { _ in clockPreferencesChanged() }
    }
}
