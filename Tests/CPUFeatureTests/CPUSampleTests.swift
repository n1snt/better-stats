import XCTest
@testable import CPUFeature

final class CPUSampleTests: XCTestCase {
    let zero = CoreTicks(user: 0, system: 0, idle: 0, nice: 0)

    // ../stats/Modules/CPU/readers.swift LoadReader: sum ticks for split and total, include nice only per core.
    func testWeightedTotalAndClusterAverages() throws {
        let sample = try CPUSample.measure(previous: [zero, zero], current: [
            .init(user: 5, system: 2, idle: 1, nice: 2), .init(user: 0, system: 0, idle: 20, nice: 0)
        ], clusters: [0: .efficiency, 1: .efficiency], physicalCount: 1, averages: nil)
        XCTAssertEqual(sample.totalUsage, 7.0 / 30)
        XCTAssertEqual(sample.systemLoad, 2.0 / 30)
        XCTAssertEqual(sample.userLoad, 5.0 / 30)
        XCTAssertEqual(sample.idleLoad, 21.0 / 30)
        XCTAssertEqual(sample.coreUsage(showHyperthreads: true), [0.9, 0])
        XCTAssertEqual(sample.coreUsage(), [0.45])
        XCTAssertEqual(sample.clusterUsage, [.efficiency: 0.45])
    }

    func testZeroTickCoreStaysAtItsIndexAfterRollover() throws {
        let sample = try CPUSample.measure(previous: [zero, .init(user: .max, system: 3, idle: 0, nice: 8)],
                                           current: [zero, .init(user: 0, system: 3, idle: 1, nice: 8)],
                                           clusters: [0: .performance, 1: .efficiency], physicalCount: nil, averages: nil)
        XCTAssertEqual(sample.totalUsage, 0.5)
        XCTAssertEqual(sample.perCore.map(\.id), [0, 1])
        XCTAssertEqual(sample.coreUsage(), [nil, 0.5])
        XCTAssertEqual(sample.clusterUsage, [.efficiency: 0.5])
    }

    func testRejectsEmptyIntervalTopologyChangeAndReset() {
        for counters in [[zero], [], [.init(user: 1, system: 0, idle: 0, nice: 0)]] {
            XCTAssertThrowsError(try CPUSample.measure(previous: counters, current: [zero], clusters: [:],
                                                        physicalCount: nil, averages: nil))
        }
    }

    func testProcessPercentUsesOneCoreAs100AndRejectsReusedPID() {
        typealias C = CPUProcessReader.Counter
        let old = C(startSeconds: 2, startMicroseconds: 3, cpuTicks: 20, time: 90)
        XCTAssertEqual(C(startSeconds: 2, startMicroseconds: 3, cpuTicks: 35, time: 100).percent(since: old), 150)
        XCTAssertNil(C(startSeconds: 2, startMicroseconds: 4, cpuTicks: 35, time: 100).percent(since: old))
        XCTAssertNil(C(startSeconds: 2, startMicroseconds: 3, cpuTicks: 3, time: 100).percent(since: old))
        XCTAssertNil(old.percent(since: old))
    }
}
