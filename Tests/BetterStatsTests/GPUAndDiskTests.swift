import Foundation
import MonitoringCore
import XCTest
@testable import BetterStats

final class GPUAndDiskTests: XCTestCase {
    func testLiveDiskSelectionAndHiddenDetails() throws {
        let suite = "DiskReaderTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        guard let root = DiskVolume.discover()?.first(where: { $0.url.path == "/" }) else { throw XCTSkip("No local startup volume.") }
        defaults.set(root.id, forKey: DiskSetting.volume.rawValue)
        defaults.set(["SMART", "Top processes"], forKey: Metric.disk.hiddenSectionsKey)
        let reader = DiskReader(defaults: defaults)
        let closed = try reader.read(details: false)
        XCTAssertTrue(closed.sections.isEmpty)
        XCTAssertNil(closed.readRate)
        XCTAssertTrue((0...1).contains(try XCTUnwrap(closed.fraction)))
        let open = try reader.read(details: true)
        XCTAssertTrue(open.sections.contains { $0.visibilityTitle == "Volume" })
        XCTAssertTrue(open.sections.contains { $0.visibilityTitle == "Activity" })
        XCTAssertFalse(open.sections.contains { ["SMART", "Top processes"].contains($0.visibilityTitle) })
        defaults.set("disconnected-test-volume", forKey: DiskSetting.volume.rawValue)
        XCTAssertNil(try reader.read(details: false).fraction)
    }

    func testLiveGPUSelectionAndHiddenProcesses() throws {
        let suite = "GPUReaderTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        guard let gpu = GPUDevice.discover().first else { throw XCTSkip("No IOAccelerator on this Mac.") }
        defaults.set(gpu.id, forKey: GPUSetting.device.rawValue)
        defaults.set(["Top processes"], forKey: Metric.gpu.hiddenSectionsKey)
        let reader = GPUReader(defaults: defaults)
        let open = try reader.read(details: true)
        XCTAssertFalse(open.sections.contains { $0.visibilityTitle == "Top processes" })
        if let fraction = open.fraction { XCTAssertTrue((0...1).contains(fraction)) }
        if open.sections.contains(where: { section in section.rows.contains { ["Memory in use", "VRAM in use"].contains($0.label) } }) {
            let chart = try XCTUnwrap(open.sections.first { $0.visibilityTitle == "Memory usage history" }?.chart)
            XCTAssertEqual(chart.unit, " MiB")
            XCTAssertNotNil(chart.samples.last.flatMap { $0 })
        }
        defaults.set("disconnected-test-gpu", forKey: GPUSetting.device.rawValue)
        let missing = try reader.read(details: false)
        XCTAssertNil(missing.fraction)
        XCTAssertTrue(missing.sections.isEmpty)
    }

    // Ported from Stats Tests/Disk.swift. Unlike Stats, an unavailable rate is nil.
    func testCounterValidationAndIndependentRecovery() {
        for value: Any? in [nil, "123", NSNumber(value: true), -1, 1.5, Double.nan, Double.infinity] {
            XCTAssertNil(hardwareCounter(value))
        }
        XCTAssertEqual(hardwareCounter(NSNumber(value: UInt64.max)), UInt64.max)
        let first = DiskCounters(read: 0, written: 100, time: 1)
        let next = DiskCounters(read: 5000, written: nil, time: 2_500_000_001)
        XCTAssertEqual(next.rates(since: first).read, 2000)
        XCTAssertNil(next.rates(since: first).write)
        let reset = DiskCounters(read: 3, written: 200, time: 3_500_000_001)
        XCTAssertNil(reset.rates(since: next).read)
        XCTAssertNil(reset.rates(since: next).write)
        let recovered = DiskCounters(read: 3, written: 300, time: 4_500_000_001)
        XCTAssertEqual(recovered.rates(since: reset).read, 0)
        XCTAssertEqual(recovered.rates(since: reset).write, 100)
        XCTAssertNil(recovered.rates(since: nil).write)
    }

    func testInvalidElapsedAndLargeCounters() {
        for elapsed in [0, -1, .nan, .infinity] { XCTAssertNil(DiskCounters.rate(200, since: 100, elapsed: elapsed)) }
        XCTAssertEqual(DiskCounters.rate(.max, since: .max - 100, elapsed: 1e-9), 100_000_000_000)
        XCTAssertNil(DiskCounters.rate(.max, since: 0, elapsed: 1e-9))
    }

    // IOAccelerator PerformanceStatistics and IOUserClientCreator/AppUsage layouts from Modules/GPU/reader.swift.
    func testGPUUtilizationAndQueues() {
        for value: Any? in [nil, "10", true, -1, 101, Double.nan] { XCTAssertNil(GPUReader.fraction(value)) }
        XCTAssertEqual(GPUReader.fraction(0), 0)
        XCTAssertEqual(GPUReader.fraction(20), 0.2)
        func client(_ values: [Any]) -> GPUProcesses.Client? {
            .init(creator: "pid 42, WindowServer", usage: values.map { ["accumulatedGPUTime": $0] })
        }
        XCTAssertEqual(client([10, 20])?.nanos, 30)
        XCTAssertEqual(client([10])?.pid, 42)
        XCTAssertEqual(client([10])?.name, "WindowServer")
        XCTAssertNil(client([true, 5]))
        XCTAssertNil(client([UInt64.max, UInt64(1)]))
    }

    func testCapacityAndText() throws {
        XCTAssertNil(DiskReader.Space(total: 0, free: 0))
        XCTAssertNil(DiskReader.Space(total: 50, free: 51))
        let space = try XCTUnwrap(DiskReader.Space(total: 1000, free: 250))
        XCTAssertEqual(space.fraction, 0.75)
        XCTAssertEqual(DiskReader.text("$percentage.used used / $percentage.free free", space: space), "75% used / 25% free")
    }

    // Stats Tests/Kit.swift, testUnitsGetReadableSpeed_byte/bit/fixedUnit. Keep invalid readings nil.
    func testUserSelectedDiskRateUnits() throws {
        let suite = "DiskRateFormatTests-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(DiskRateFormat(defaults).speed(2_500_000), "2.5 MB/s")
        defaults.set("bit", forKey: DiskSetting.base.rawValue)
        XCTAssertEqual(DiskRateFormat(defaults).speed(500_000), "4.0 Mb/s")
        defaults.set("MB", forKey: DiskSetting.unit.rawValue)
        XCTAssertEqual(DiskRateFormat(defaults).speed(500_000), "4.00 Mb/s")
        XCTAssertEqual(DiskRateFormat(defaults).speed(0), "0.00 Mb/s")
        for invalid: Double? in [nil, -1, .nan, .infinity] { XCTAssertNil(DiskRateFormat(defaults).speed(invalid)) }
    }

    // Synthetic diskutil info -plist payload. NVMe data units are 512,000 bytes (Modules/Disk/readers.swift).
    func testSMARTDoesNotInventUnsupportedHealth() {
        let health = DiskHealth(["SMARTStatus": "Verified", "SMARTDeviceSpecificKeysMayVaryNotGuaranteed": [
            "TEMPERATURE": 305, "PERCENTAGE_USED": true, "DATA_UNITS_READ_0": 1, "DATA_UNITS_READ_1": 0,
            "DATA_UNITS_WRITTEN_0": 1, "DATA_UNITS_WRITTEN_1": 1, "MEDIA_ERRORS_0": 0, "MEDIA_ERRORS_1": 0
        ] as [String: Any]])
        let rows = health.rows(temperature: .celsius)
        XCTAssertEqual(health.rows(temperature: .fahrenheit).first { $0.label == "Temperature" }?.value, "90 °F")
        XCTAssertEqual(rows.first { $0.label == "Temperature" }?.value, "32 °C")
        XCTAssertNil(rows.first { $0.label == "Life remaining" })
        XCTAssertNil(rows.first { $0.label == "Lifetime written" })
        XCTAssertEqual(rows.first { $0.label == "Lifetime read" }?.value, DiskReader.size(512_000))
        XCTAssertEqual(rows.first { $0.label == "Media errors" }?.value, "0")
    }
}
