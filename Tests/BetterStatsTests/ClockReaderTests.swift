@testable import BetterStats
import Foundation
import MonitoringCore
import XCTest

final class ClockReaderTests: XCTestCase {
    func testIndependentMenuAndPopupOrderAndLivePreferenceChanges() throws {
        let suite = "tests.clock.\(UUID())", defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ClockReader(defaults: defaults)
        XCTAssertEqual(try reader.read(details: false).lines.count, 1)
        defaults.set(false, forKey: ClockPreferences.calendarKey)
        let clocks = [
            SavedClock(name: "A", format: "'A'", popupIndex: 2),
            SavedClock(name: "B", format: "'B'", enabled: false, popupIndex: 0),
            SavedClock(name: "C", format: "'C'", popupState: false, popupIndex: 1)
        ]
        try defaults.set(JSONEncoder().encode(clocks), forKey: ClockPreferences.listKey)
        let reading = try reader.read(details: true)
        XCTAssertEqual(reading.lines, ["A", "C"])
        XCTAssertEqual(reading.sections.first?.clocks.map(\.name), ["B", "A"])
        XCTAssertEqual(try reader.read(details: false).sections, [])
        defaults.set(Data("[]".utf8), forKey: ClockPreferences.listKey)
        XCTAssertEqual(try reader.read(details: true).lines, [])
    }

    func testLegacyCalendarPreferenceYieldsToAnExplicitSectionChoice() throws {
        let suite = "tests.clock.\(UUID())", defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = ClockReader(defaults: defaults)
        func sections() throws -> [String] { try reader.read(details: true).sections.map(\.visibilityTitle) }
        XCTAssertEqual(try sections(), ["Calendar", "Clocks"])
        defaults.set(false, forKey: ClockPreferences.calendarKey)
        XCTAssertEqual(try sections(), ["Clocks"])
        defaults.set(["Clocks"], forKey: Metric.clock.hiddenSectionsKey)
        XCTAssertEqual(try sections(), ["Calendar"])
        defaults.set(["Calendar"], forKey: Metric.clock.hiddenSectionsKey)
        XCTAssertEqual(try sections(), ["Clocks"])
    }

    // RFC 5905 header: a server echoes the client's transmit field and sends a 32.32 timestamp.
    func testNTPReplyValidationAndEraRollover() throws {
        let near = Date(timeIntervalSince1970: 2_085_978_497) // 2036-02-07, one second into era 1.
        let origin = Data(1...8)
        var data = Data(repeating: 0, count: 48)
        data[0] = 0x24
        data[1] = 2
        data.replaceSubrange(24..<32, with: origin)
        data[35] = 1
        data[36] = 128
        data[43] = 1
        data[44] = 128
        func parsed() -> Date? { ClockNetworkTime.serverDate(data, origin: origin, near: near) }
        XCTAssertEqual(parsed(), near.addingTimeInterval(0.5))
        data[0] |= 0xc0
        XCTAssertNil(parsed())
        data[0] = 0x24
        data[1] = 0
        XCTAssertNil(parsed())
        data[1] = 2
        data[24] = 0
        XCTAssertNil(parsed())
        XCTAssertNil(ClockNetworkTime.serverDate(Data(), origin: origin, near: near))
    }
}
