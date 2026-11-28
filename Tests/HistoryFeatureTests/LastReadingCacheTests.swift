import Foundation
import Testing
@testable import HistoryFeature

// Synthetic clock/values from the contract of Stats Kit/module/reader.swift and
// Kit/plugins/DB.swift (first valid value; >10 intervals; writes >=30s apart).
// The pinned Tests/Kit.swift has no history tests; no module enables minute buckets.
@Test func restoreThrottleAndExplicitReset() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("network.json")
    var cache = LastReadingCache<UInt64>(file: file)
    let reader = LastReadingCache<UInt64>(file: file)
    let date = Date(timeIntervalSince1970: 1_000_000)
    #expect(try reader.restore() == nil)
    try cache.record(42, interval: 1, at: date, uptime: 0)
    #expect(try reader.restore()?.value == 42)
    try cache.record(100, interval: 1, at: date.addingTimeInterval(29), uptime: 29)
    #expect(try reader.restore()?.value == 42)
    try cache.record(101, interval: 5, at: date.addingTimeInterval(50), uptime: 50)
    #expect(try reader.restore()?.value == 42)
    try cache.record(102, interval: 5, at: date.addingTimeInterval(55), uptime: 55)
    #expect(try reader.restore()?.value == 102)
    try cache.record(0, interval: 5, at: date.addingTimeInterval(56), uptime: 56)
    try cache.flush()
    #expect(try reader.restore()?.value == 0)
    #expect(try reader.restore()?.date == date.addingTimeInterval(56))
}

@Test func failedReplacementLeavesPreviousValueAndCorruptionIsNotZero() throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    var cache = LastReadingCache<Double>(file: file)
    let date = Date()
    try cache.record(2.5, interval: 1, at: date, uptime: 1)
    #expect(throws: EncodingError.self) {
        try cache.record(.nan, interval: 1, at: date, uptime: 32)
    }
    #expect(try cache.restore()?.value == 2.5)
    try Data("{".utf8).write(to: file)
    #expect(throws: DecodingError.self) { try cache.restore() }
}
