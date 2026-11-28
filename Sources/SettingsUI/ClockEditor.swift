import MonitoringCore
import SwiftUI

struct ClockEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var clock: SavedClock
    let save: (SavedClock) -> Void

    init(initial: SavedClock, save: @escaping (SavedClock) -> Void) {
        _clock = State(initialValue: initial)
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Clock").font(.headline)
            Form {
                TextField("Name", text: $clock.name)
                TextField("Date format", text: $clock.format)
                    .help("For example, yyyy-MM-dd HH:mm:ss or h:mm a.")
                Picker("Time zone", selection: $clock.tz) {
                    Text("Local").tag("local")
                    Divider()
                    ForEach(SavedClock.offsets, id: \.self) { zone in
                        Text(zone == "0" ? "UTC" : "UTC\(zone.hasPrefix("-") ? "" : "+")\(zone)").tag(zone)
                    }
                    Divider()
                    ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) }
                }
                Picker("Calendar", selection: $clock.calendar) {
                    ForEach(SavedClock.calendars, id: \.self) {
                        Text((Locale.current as NSLocale).localizedString(forCalendarIdentifier: $0) ?? $0).tag($0)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(clock); dismiss() }.keyboardShortcut(.defaultAction).disabled(!clock.isValid)
            }
        }.padding(20).frame(width: 380)
    }
}
