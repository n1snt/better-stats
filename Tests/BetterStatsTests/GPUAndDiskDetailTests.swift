import Foundation
import XCTest
@testable import BetterStats

final class GPUAndDiskDetailTests: XCTestCase {
    // Stats Modules/GPU/reader.swift: DCP swap counts and ANE energy. Never divide energy by guessed TDP.
    func testReportRequiresCompleteMonotonicCountersAndKnownUnits() {
        var series = GPUCounterSeries()
        let first = GPUCounterSeries.ID(driver: 1, channel: 11), second = GPUCounterSeries.ID(driver: 1, channel: 12)
        func joules(_ a: Int64, _ b: Int64) -> [GPUCounterSeries.ID: GPUCounterSeries.Value] {
            [first: .init(count: a, divisor: 1e3), second: .init(count: b, divisor: 1e6)]
        }
        XCTAssertNil(series.rate(joules(1000, 0), at: 1, expecting: 2))
        XCTAssertEqual(series.rate(joules(1500, 1_500_000), at: 1_000_000_001, expecting: 2), 2)
        XCTAssertEqual(series.rate(joules(1500, 1_500_000), at: 2_000_000_001, expecting: 2), 0)
        XCTAssertNil(series.rate(joules(1, 2_000_000), at: 3_000_000_001, expecting: 2))
        XCTAssertNil(series.rate([first: .init(count: 2, divisor: 1e3)], at: 4_000_000_001, expecting: 2))
        XCTAssertNil(series.rate(joules(3, 2_000_005), at: 5_000_000_001, expecting: 2))
        XCTAssertNil(GPUCounterSeries.jouleDivisor("cycles"))
        XCTAssertEqual(GPUCounterSeries.jouleDivisor("µJ"), 1e6)
    }

    func testGPUUsesActualMemoryCountersAndDoesNotMixDevicesOrMemoryKinds() {
        var history = GPUMemoryHistory()
        let missing = GPUMemory(["In use system memory": true])
        history.record(missing, device: 1, capacity: 3)
        XCTAssertNil(history.section)
        let shared = GPUMemory(["In use system memory": 2_097_152])
        history.record(shared, device: 1, capacity: 3)
        history.record(missing, device: 1, capacity: 3)
        XCTAssertEqual(history.section?.chart?.samples, [2, nil])
        let vram = GPUMemory(["vramUsedBytes": 1_048_576, "vramFreeBytes": -1])
        XCTAssertNil(vram.vramFree)
        history.record(vram, device: 1, capacity: 2)
        history.record(shared, device: 1, capacity: 2)
        XCTAssertEqual(history.section?.chart?.samples, [1, nil])
        history.record(shared, device: 2, capacity: 2)
        XCTAssertEqual(history.section?.chart?.samples, [2])
    }

    func testDiskVolumeChartsAreBoundedAndResetOnReplacementOrWhenNotShown() {
        var h = DiskVolumeHistories()
        func add(_ driver: UInt64, _ read: Double?, _ write: Double?, showRead: Bool = true, showWrite: Bool = true) -> [[Double?]] {
            h.sections(id: "uuid", name: "Drive", driver: driver, read: read, write: write, showRead: showRead,
                       showWrite: showWrite, capacity: 2).compactMap { $0.chart?.samples }
        }
        XCTAssertEqual(add(1, nil, nil), [[nil], [nil]])
        XCTAssertEqual(add(1, 10, 2), [[nil, 10], [nil, 2]])
        XCTAssertEqual(add(1, 9, nil, showWrite: false), [[10, 9]])
        XCTAssertEqual(add(2, 1, 0), [[1], [0]])
        h.keep([])
        XCTAssertEqual(add(2, 2, 0), [[2], [0]])
        XCTAssertTrue(add(2, 3, 1, showRead: false, showWrite: false).isEmpty)
    }
}
