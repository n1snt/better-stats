import AppKit
import XCTest
import StatsUI

final class MenuBarWidgetTests: XCTestCase {
    // Defaults and the 0.12/0.58 samples are from Modules/{CPU,RAM,Net,Sensors}/config.plist
    // in Stats d57b39db. Sensors marks mini and sensors; prefer mini deterministically.
    @MainActor func testDefaultsAndFirstReads() {
        let cpu = MenuBarWidget(module: .cpu)
        let ram = MenuBarWidget(module: .ram)
        XCTAssertEqual(cpu.style, .mini)
        XCTAssertEqual(ram.style, .mini)
        XCTAssertEqual(WidgetModule.sensors.defaultStyle, .mini)
        XCTAssertEqual(WidgetModule.network.defaultStyle, .speed)
        XCTAssertEqual(cpu.displayText, "—")
        XCTAssertNil(cpu.hitTest(NSPoint(x: cpu.bounds.midX, y: cpu.bounds.midY)))
        XCTAssertGreaterThan(cpu.intrinsicContentSize.width, 0)
        XCTAssertTrue(cpu.update(.cpu(usage: 0.12)))
        XCTAssertEqual(cpu.displayText, "12%")
        XCTAssertTrue(ram.update(.ram(usage: 0.58)))
        XCTAssertEqual(ram.displayText, "58%")
    }

    @MainActor func testPressureColorIsAlsoSpoken() {
        let ram = MenuBarWidget(module: .ram)
        ram.update(.ram(usage: 0.58, pressure: .warning))
        ram.setColor(.pressure)
        XCTAssertEqual(ram.spokenValue, "58%, memory pressure warning")
        ram.update(.ram(usage: 0.58, pressure: .critical))
        XCTAssertEqual(ram.spokenValue, "58%, memory pressure critical")
        ram.setColor(.automatic)
        XCTAssertEqual(ram.spokenValue, "58%")
    }

    // Synthetic tick sequence: user only sees whole percentages. Missing is not zero.
    @MainActor func testFailureAndRecovery() {
        let widget = MenuBarWidget(module: .cpu)
        XCTAssertFalse(widget.update(nil))
        XCTAssertTrue(widget.update(.cpu(usage: 0.12)))
        XCTAssertFalse(widget.update(.ram(usage: 0.42)))
        XCTAssertFalse(widget.update(.cpu(usage: 0.121)))
        XCTAssertTrue(widget.update(nil))
        XCTAssertEqual(widget.displayText, "—")
        XCTAssertFalse(widget.update(.cpu(usage: .nan)))
        XCTAssertFalse(widget.update(.cpu(usage: 1.1)))
        XCTAssertTrue(widget.update(.cpu(usage: 0)))
        XCTAssertEqual(widget.displayText, "0%")
    }

    // Byte-unit fixtures ported from Stats Tests/Kit.swift::testUnitsGetReadableSpeed_byte.
    // The 1024 B/s activity-color threshold is in Kit/Widgets/Speed.swift, not the unit formatter.
    @MainActor func testSpeedRowsAndActivity() {
        let widget = MenuBarWidget(module: .network)
        for (bytes, text) in [(0.0, "0 KB/s"), (999, "0 KB/s"), (1_000, "1 KB/s"),
                              (500_000, "500 KB/s"), (2_500_000, "2.5 MB/s"), (150_000_000, "150 MB/s"),
                              (2_000_000_000, "2.0 GB/s"), (2_000_000_000_000, "2.0 TB/s")] {
            widget.update(.network(uploadBytesPerSecond: bytes, downloadBytesPerSecond: 999))
            XCTAssertEqual(widget.displayText, "Upload \(text), download 0 KB/s")
        }
        widget.update(.network(uploadBytesPerSecond: 1023, downloadBytesPerSecond: 0))
        XCTAssertTrue(widget.update(.network(uploadBytesPerSecond: 1024, downloadBytesPerSecond: 0)))
        XCTAssertFalse(widget.update(.network(uploadBytesPerSecond: 1025, downloadBytesPerSecond: 0)))
        XCTAssertTrue(widget.update(nil))
        XCTAssertEqual(widget.displayText, "Upload —, download —")
    }

    // Temperatures taken from Sensors/config.plist's stack preview (not a hardware trace).
    @MainActor func testChangingSensorStyleUsesExistingMeasurement() {
        let widget = MenuBarWidget(module: .sensors)
        widget.update(.sensors(selected: "38°", stack: ["38°", "41°"]))
        XCTAssertEqual(widget.displayText, "38°")
        XCTAssertTrue(widget.setStyle(.stack))
        XCTAssertEqual(widget.displayText, "38°, 41°")
        XCTAssertFalse(widget.setStyle(.speed))
        XCTAssertFalse(widget.setStyle(.stack))
        XCTAssertTrue(widget.setStyle(.icon))
        XCTAssertFalse(widget.update(.sensors(selected: "41°", stack: [])))
        XCTAssertTrue(widget.setStyle(.mini))
        XCTAssertEqual(widget.displayText, "41°")
        widget.setStyle(.stack)
        XCTAssertEqual(widget.displayText, "—")
        XCTAssertEqual(widget.spokenValue, "Unavailable")
        XCTAssertEqual(widget.accessibilityValue() as? String, "Unavailable")
        XCTAssertGreaterThanOrEqual(widget.intrinsicContentSize.width, 22)
        XCTAssertFalse(widget.update(nil))
        XCTAssertTrue(widget.update(.sensors(selected: "42°", stack: ["42°"])))
        XCTAssertEqual(widget.spokenValue, "42°")
    }

    // Synthetic three-slot chart: nil ticks leave gaps, steady state does not invalidate.
    @MainActor func testChartGapsSteadyStateAndReset() {
        let chart = HistoryChartView(capacity: 3)
        XCTAssertFalse(chart.append(nil))
        for _ in 0..<3 { XCTAssertTrue(chart.append(0.25)) }
        XCTAssertEqual(chart.displayText, "25%")
        XCTAssertFalse(chart.append(0.25))
        XCTAssertTrue(chart.append(.infinity))
        XCTAssertEqual(chart.displayText, "—")
        XCTAssertTrue(chart.append(0.5))
        chart.reset()
        XCTAssertFalse(chart.append(nil))
        XCTAssertEqual(chart.displayText, "—")
    }

    @MainActor func testChartUsesLastReadWhenSelected() {
        let widget = MenuBarWidget(module: .ram, style: .speed)
        XCTAssertEqual(widget.style, .mini)
        widget.update(.ram(usage: 0.58))
        XCTAssertTrue(widget.setStyle(.lineChart))
        XCTAssertEqual(widget.displayText, "58%")
        XCTAssertTrue(widget.update(nil))
        XCTAssertEqual(widget.displayText, "—")
        XCTAssertTrue(widget.setStyle(.mini))
        XCTAssertEqual(widget.displayText, "—")
    }

    // Keep Stats' 2-row speed layout, but reserve space for both its arrow and long unit strings.
    @MainActor func testLongValuesFitBetweenWidgetInsets() {
        let widget = MenuBarWidget(module: .network)
        let base = widget.intrinsicContentSize.width
        widget.update(.network(uploadBytesPerSecond: 1e26, downloadBytesPerSecond: 0))
        let font = NSFont.systemFont(ofSize: 9, weight: .light)
        let textWidth = ("100000000000000.0 TB/s" as NSString).size(withAttributes: [.font: font]).width
        XCTAssertGreaterThan(widget.intrinsicContentSize.width, base)
        XCTAssertGreaterThanOrEqual(widget.intrinsicContentSize.width, textWidth + 6 + 8)
        widget.update(nil)
        XCTAssertEqual(widget.intrinsicContentSize.width, base)

        for module in WidgetModule.allCases {
            let label = MenuBarWidget(module: module, style: .label)
            for letter in module.rawValue.uppercased().prefix(3) {
                let glyph = (String(letter) as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 7)])
                XCTAssertGreaterThanOrEqual(label.intrinsicContentSize.width, glyph.width + 6)
            }
        }
    }
}
