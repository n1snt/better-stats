import Darwin
import XCTest
@testable import RAMFeature

final class RAMReaderTests: XCTestCase {
    // Formula from stats/Modules/RAM/readers.swift. Deliberately not hw.free_count.
    private func fixture() -> vm_statistics64 {
        var vm = vm_statistics64()
        vm.active_count = 5
        vm.inactive_count = 4
        vm.speculative_count = 1
        vm.wire_count = 3
        vm.compressor_page_count = 2
        vm.purgeable_count = 1
        vm.external_page_count = 2
        vm.swapins = 123
        vm.swapouts = .max
        return vm
    }

    private func sample(_ vm: vm_statistics64, total: Int64 = 80 * 1024,
                        pressure: Int32 = 2, memoryLevel: Int32 = 71) throws -> RAMSample {
        try RAMSample(total: total, pageSize: 4096, vm: vm, swap: nil, pressure: pressure, memoryLevel: memoryLevel)
    }

    func testUsageAndPressure() throws {
        let read = try sample(fixture())
        XCTAssertEqual([read.active, read.inactive, read.wired, read.compressed, read.app, read.cache,
                        read.used, read.free], [5, 4, 3, 2, 7, 3, 12, 8].map { $0 * 4096 })
        XCTAssertEqual(read.usage, 0.6)
        XCTAssertEqual(read.swapins, 123)
        XCTAssertEqual(read.swapouts, .max)
        XCTAssertEqual(read.pressure, .warning)
        XCTAssertEqual(read.pressurePercentage, 29)
        XCTAssertNil(read.swap)
    }

    func testInconsistentPageCountsFailWithoutSaturating() throws {
        var vm = fixture()
        XCTAssertThrowsError(try sample(vm, total: 0))
        XCTAssertThrowsError(try sample(vm, total: 11 * 4096))
        vm.external_page_count = 12
        XCTAssertThrowsError(try sample(vm))
    }

    func testInvalidOptionalMeasurementsDoNotBecomeNormalOrZero() throws {
        let read = try sample(fixture(), pressure: 0, memoryLevel: 101)
        XCTAssertNil(read.pressure)
        XCTAssertNil(read.pressurePercentage)
        var swap = xsw_usage()
        swap.xsu_total = 4096
        XCTAssertNil(RAMSwap(swap))
        swap.xsu_used = 1024
        swap.xsu_avail = 3072
        XCTAssertEqual(RAMSwap(swap)?.free, 3072)
        XCTAssertEqual(RAMSwap(xsw_usage())?.used, 0)
    }

    func testLiveReader() throws {
        let sample = try RAMReader().read()
        XCTAssertGreaterThan(sample.total, 0)
        XCTAssertTrue((0...1).contains(sample.usage))
        XCTAssertEqual(sample.used + sample.free, sample.total)
    }
}
