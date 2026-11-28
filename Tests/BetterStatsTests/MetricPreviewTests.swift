import XCTest
@testable import BetterStats

final class MetricPreviewTests: XCTestCase {
    // Synthetic disk sample: read counter has no usable delta, write delta is genuinely zero.
    func testDiskPreviewSharesHistoryAndDoesNotConvertMissingToIdle() {
        var history = PopupHistory(capacity: 3)
        history.record(.module(.init(metric: .disk, readRate: 42, writeRate: 200)))
        let reading = MetricReading.module(.init(metric: .disk, fraction: .nan, readRate: nil, writeRate: 0))
        history.record(reading)
        let sections = reading.previewSections(history: history, units: PopupUnits())
        XCTAssertNil(sections[0].rows[0].value)
        XCTAssertNil(sections[0].rows[1].value)
        XCTAssertEqual(sections[0].rows[2].value, "0 B/s")
        XCTAssertEqual(sections[1].chart?.samples, [42, nil])
        XCTAssertEqual(sections[2].chart?.samples, [200, 0])
    }
}
