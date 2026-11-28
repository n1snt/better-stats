import XCTest
@testable import NetworkFeature

final class NetworkProcessRateTests: XCTestCase {
    // nettop -P -L 1 -n -J bytes_in,bytes_out: Darwin header/row layout, synthetic PIDs and counters.
    // Stats Modules/Net/readers.swift ranks by the larger of the upload/download deltas.
    private func snapshot(_ rows: String) throws -> NetworkProcessCounters {
        try NetworkProcessCounters(",bytes_in,bytes_out,\n" + rows)
    }

    func testProcessTurnoverDoesNotChangeSystemTraffic() throws {
        var meter = NetworkProcessMeter()
        let (_, start) = try meter.record(snapshot("App.Name.53,20,100,\nold.55,9900,9900,"), at: 0, limit: 1)
        guard case .collecting = start else { return XCTFail("First snapshot is not a measurement") }
        let (totals, measured) = try meter.record(snapshot("App.Name.53,30,102,\nnew.56,500,500,"),
                                                  at: 2_000_000_000, limit: 1)
        XCTAssertEqual(totals.received, 10)
        XCTAssertEqual(totals.sent, 2)
        guard case let .measured(rows) = measured else { return XCTFail() }
        XCTAssertEqual(rows.map(\.pid), [53])
        XCTAssertEqual(rows.first?.name, "App.Name")
        XCTAssertEqual(rows.first?.receivedBytesPerSecond, 5)
        XCTAssertEqual(rows.first?.sentBytesPerSecond, 1)
        let (next, hidden) = try meter.record(snapshot("App.Name.53,30,109,"), at: 3_000_000_000, limit: 0)
        XCTAssertEqual(next.sent, 9)
        guard case .hidden = hidden else { return XCTFail("Zero limit must not rank processes") }
    }

    func testMalformedMissingAndRegressingCountersAreNotIdle() throws {
        for rows in ["", "bad,1,2,", "name.1,-1,2,", "name.1,1,,", "a.1,1,2,\nb.1,2,3,"] {
            XCTAssertThrowsError(try snapshot(rows))
        }
        var meter = NetworkProcessMeter()
        _ = try meter.record(snapshot("a,b.12,10,10,"), at: 1, limit: 0)
        XCTAssertThrowsError(try meter.record(snapshot("a,b.12,1,11,"), at: 2, limit: 0))
        XCTAssertThrowsError(try meter.record(snapshot("different.13,1,1,"), at: 3, limit: 0))
    }

    func testVPNAdjustmentPreservesUnadjustedTotals() throws {
        var accumulator = NetworkAccumulator()
        XCTAssertThrowsError(try accumulator.record(.init(received: 0, sent: 0, bitsPerSecond: 0), on: "en0", at: 0))
        var sample = try accumulator.record(.init(received: 10, sent: 12, bitsPerSecond: 0), on: "en0", at: 1_000_000_000)
        sample.adjustVPNBandwidth()
        XCTAssertEqual(sample.receivedBytesPerSecond, 5)
        XCTAssertEqual(sample.sentBytesPerSecond, 6)
        XCTAssertEqual(sample.totalSentBytes, 12)
    }

}
