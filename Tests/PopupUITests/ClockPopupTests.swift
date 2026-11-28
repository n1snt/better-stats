import AppKit
@testable import PopupUI
import XCTest

final class ClockPopupTests: XCTestCase {
    // Stats Modules/Clock/popup.swift: local weekday order, six weeks, visible month stays local to the view.
    @MainActor func testMonthNavigationAndCopyOnALeapDay() throws {
        _ = NSApplication.shared
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        let leapDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 2, day: 29)))
        let month = ClockMonth(date: leapDay, weekNumbers: true, calendar: calendar)
        let days = month.days(in: leapDay)
        XCTAssertEqual(days.count, 42)
        XCTAssertEqual(days[31], leapDay)
        XCTAssertEqual(month.weekdayLabels.first, "M")
        XCTAssertEqual(calendar.component(.weekOfYear, from: days[0]), 5)
        let body = PopupBody()
        body.update(.init(sections: [.init(month: month)]))
        let view = try XCTUnwrap(body.subviews.compactMap { $0 as? ClockPopupCalendar }.first)
        let page = view.rootView.page
        page.move(-2)
        XCTAssertEqual(calendar.component(.year, from: page.month), 2023)
        XCTAssertEqual(calendar.component(.month, from: page.month), 12)
        body.update(.init(sections: [.init(month: month), .init(title: "Network time")]))
        XCTAssertTrue(body.subviews.contains { $0 === view })
        page.move(1)
        XCTAssertEqual(calendar.component(.month, from: page.month), 1)
        page.today()
        XCTAssertEqual(page.month, leapDay)
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        ClockPopupCalendar.copy(leapDay, in: month, to: clipboard)
        XCTAssertEqual(clipboard.string(forType: .string), "02/29/2024")
        body.update(.init(sections: []))
        XCTAssertNil(view.superview)
    }

    func testHandsAndDayOffsetUseRemoteZoneOrStayMissing() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: 22, minute: 30, second: 15)))
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT: 20_700)) // Nepal: 04:15:15 the next day.
        let clock = PopupClock(name: "Kathmandu", time: "04:15:15", date: date, zone: zone, isLocal: false, localCalendar: calendar)
        XCTAssertEqual(clock.hands, [4.25 / 12, 0.25, 0.25])
        XCTAssertEqual(clock.zoneLabel, "GMT+5:45")
        XCTAssertTrue(try XCTUnwrap(clock.weekday).hasSuffix(" · +1"))
        let missing = PopupClock(name: "Kathmandu", time: nil, date: nil, zone: zone, isLocal: false)
        XCTAssertTrue(missing.hands.isEmpty)
        XCTAssertNil(missing.zoneLabel)
        XCTAssertNil(missing.weekday)
    }
}
