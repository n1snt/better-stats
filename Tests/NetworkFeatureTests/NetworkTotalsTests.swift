import XCTest
@testable import NetworkFeature

final class NetworkTotalsTests: XCTestCase {
    // Synthetic counters. Stats UsageReader.setup restores totals, not bandwidth;
    // resetTotalNetworkUsage immediately saves both zero totals.
    func testCheckpointFlushRelaunchAndReset() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        func counters(_ n: UInt64) -> InterfaceCounters {
            .init(received: n, sent: n * 2, bitsPerSecond: 0)
        }
        var traffic = try NetworkTotalsStore(file: file)
        XCTAssertThrowsError(try traffic.record(counters(100), on: "en0", at: 0))
        _ = try traffic.record(counters(104), on: "en0", at: 1_000_000_000)
        let checkpoint = try Data(contentsOf: file)
        _ = try traffic.record(counters(110), on: "en0", at: 2_000_000_000)
        XCTAssertEqual(try Data(contentsOf: file), checkpoint)
        try traffic.flush()

        var resumed = try NetworkTotalsStore(file: file)
        XCTAssertThrowsError(try resumed.record(counters(950), on: "en1", at: 0)) {
            XCTAssertEqual($0 as? NetworkReadError, .awaitingBaseline)
        }
        let next = try resumed.record(counters(953), on: "en1", at: 1_000_000_000)
        XCTAssertEqual(next.totalReceivedBytes, 13)
        XCTAssertEqual(next.totalSentBytes, 26)
        XCTAssertEqual(next.receivedBytesPerSecond, 3)
        try resumed.reset()
        var afterReset = try NetworkTotalsStore(file: file)
        XCTAssertThrowsError(try afterReset.record(counters(123), on: "en0", at: 0))
        let idle = try afterReset.record(counters(123), on: "en0", at: 1_000_000_000)
        XCTAssertEqual(idle.totalReceivedBytes, 0)
        XCTAssertEqual(idle.totalSentBytes, 0)
    }

    func testMalformedPersistedTotalsDoNotRestartAtZero() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"date":100,"value":{"received":-1,"sent":2}}"#.utf8).write(to: file)
        XCTAssertThrowsError(try NetworkReader(totalsCacheURL: file)) {
            XCTAssertTrue($0 is DecodingError)
        }
    }
}
