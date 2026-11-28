import Foundation
import MonitoringCore
import XCTest

final class ClockPreferencesTests: XCTestCase {
    // Defaults and fixed offsets are from Stats Modules/Clock/main.swift at d57b39d.
    func testReferenceDefaultsAndFractionalOffsets() {
        XCTAssertEqual(SavedClock.local.format, "yyyy-MM-dd HH:mm:ss")
        XCTAssertEqual(SavedClock.local.timeZone, TimeZone.current)
        XCTAssertEqual(SavedClock(name: "St. John's", tz: "-3:30").timeZone?.secondsFromGMT(), -12_600)
        XCTAssertEqual(SavedClock(name: "Kathmandu", tz: "5:45").timeZone?.secondsFromGMT(), 20_700)
        XCTAssertNil(SavedClock(name: "Unknown", tz: "5:99").timeZone)
    }

    func testArchiveRejectsDamagedOrDuplicateClocksButPreservesEmptyList() throws {
        let encode = JSONEncoder()
        XCTAssertEqual(ClockPreferences.decode(Data("[]".utf8)), [])
        XCTAssertEqual(try ClockPreferences.decode(encode.encode([SavedClock.local])), [.local])
        XCTAssertNil(try ClockPreferences.decode(encode.encode([SavedClock.local, .local])))
        XCTAssertNil(try ClockPreferences.decode(encode.encode([SavedClock(name: "", tz: "UTC")])))
        XCTAssertNil(try ClockPreferences.decode(encode.encode([SavedClock(name: "Bad", tz: "not-a-zone")])))
        XCTAssertNil(ClockPreferences.decode(Data("not JSON".utf8)))
    }
}
