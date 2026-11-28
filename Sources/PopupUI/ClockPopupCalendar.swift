import AppKit
import SwiftUI

/// Rebuilding unrelated popup sections must not move the month the user is browsing.
@MainActor
final class ClockPopupCalendar: NSHostingView<ClockCalendarGrid> {
    init(_ month: ClockMonth) {
        super.init(rootView: ClockCalendarGrid(page: ClockCalendarPage(month)))
    }
    @available(*, unavailable) required init(rootView: ClockCalendarGrid) { fatalError() }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(_ month: ClockMonth) {
        if rootView.page.snapshot != month { rootView.page.snapshot = month }
    }

    static func copy(_ date: Date, in month: ClockMonth, to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        pasteboard.setString(month.dateText(date), forType: .string)
    }
}

@MainActor
final class ClockCalendarPage: ObservableObject {
    @Published var snapshot: ClockMonth
    @Published private var selection: Date?
    var month: Date { selection ?? snapshot.today }
    init(_ snapshot: ClockMonth) { self.snapshot = snapshot }
    func move(_ offset: Int) { selection = snapshot.month(from: month, offset: offset) }
    func today() { selection = nil }
}

struct ClockCalendarGrid: View {
    @ObservedObject var page: ClockCalendarPage
    private var snapshot: ClockMonth { page.snapshot }

    var body: some View {
        let month = page.month, calendar = snapshot.calendar
        let days = snapshot.days(in: month)
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                Text(month.formatted(.dateTime.calendarStyle(calendar).year().month(.wide)))
                    .font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                arrow("Previous month", icon: "chevron.left", offset: -1)
                Button("Today") { page.today() }.help("Return to the current month")
                arrow("Next month", icon: "chevron.right", offset: 1)
            }.controlSize(.small).padding(.bottom, 3)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: snapshot.showWeekNumbers ? 8 : 7)
            LazyVGrid(columns: columns, spacing: 2) {
                if snapshot.showWeekNumbers { Text("#").accessibilityLabel("Week number") }
                ForEach(Array(snapshot.weekdayLabels.enumerated()), id: \.offset) { Text($0.element) }
                ForEach(Array(days.enumerated()), id: \.element) { index, date in
                    if snapshot.showWeekNumbers && index.isMultiple(of: 7) {
                        let number = calendar.component(.weekOfYear, from: date)
                        Text("\(number)").foregroundStyle(.secondary).accessibilityLabel("Week \(number)")
                    }
                    let isToday = calendar.isDate(date, inSameDayAs: snapshot.today)
                    Button {
                        ClockPopupCalendar.copy(date, in: snapshot)
                    } label: {
                        Text("\(calendar.component(.day, from: date))")
                            .frame(maxWidth: .infinity, minHeight: 19)
                            .foregroundStyle(isToday ? Color.white : (calendar.isDate(date, equalTo: month, toGranularity: .month) ? Color.primary : .secondary))
                            .background { if isToday { Circle().fill(Color.red) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(isToday ? "Today, " : "")\(snapshot.dateText(date))")
                    .accessibilityHint("Copy date")
                    .help("Copy \(snapshot.dateText(date)). Double-click to open Calendar.")
                    .simultaneousGesture(TapGesture(count: 2).onEnded { openCalendar() })
                    .accessibilityAction(named: "Open Calendar") { openCalendar() }
                }
            }
            .font(.caption.monospacedDigit())
        }
        .padding(.horizontal, 4)
    }

    private func arrow(_ title: String, icon: String, offset: Int) -> some View {
        Button { page.move(offset) } label: { Image(systemName: icon) }
            .accessibilityLabel(title).help(title)
    }

    private func openCalendar() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
    }
}
