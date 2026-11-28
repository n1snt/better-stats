import Foundation

public struct ClockMonth: Equatable, Sendable {
    let today: Date
    let calendar: Calendar
    let showWeekNumbers: Bool

    public init(date: Date, weekNumbers: Bool, calendar: Calendar = .current) {
        today = calendar.startOfDay(for: date)
        self.calendar = calendar
        showWeekNumbers = weekNumbers
    }

    func month(containing date: Date) -> Date? { calendar.dateInterval(of: .month, for: date)?.start }
    func month(from date: Date, offset: Int) -> Date? {
        month(containing: date).flatMap { calendar.date(byAdding: .month, value: offset, to: $0) }
    }
    func days(in month: Date) -> [Date] {
        guard let start = self.month(containing: month),
              let week = calendar.dateInterval(of: .weekOfYear, for: start) else { return [] }
        return (0..<42).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }
    var weekdayLabels: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols, start = calendar.firstWeekday - 1
        return Array(symbols[start...]) + symbols[..<start]
    }
    func dateText(_ date: Date) -> String {
        date.formatted(.dateTime.locale(calendar.locale ?? .current).calendarStyle(calendar).year().month(.twoDigits).day(.twoDigits))
    }
}

extension Date.FormatStyle {
    func calendarStyle(_ calendar: Calendar) -> Self {
        var style = self
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return style
    }
}
