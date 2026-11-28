import AppKit
import XCTest
@testable import StatsUI

final class WidgetColorTests: XCTestCase {
    func testSettingsAreModuleSpecificAndSurviveReload() throws {
        let suite = "WidgetColorTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(WidgetColor.saved(for: .cpu, in: defaults), .automatic)
        WidgetColor.utilization.save(for: .cpu, in: defaults)
        WidgetColor.pressure.save(for: .ram, in: defaults)
        WidgetColor.orange.save(for: .network, in: defaults)
        WidgetColor.pressure.save(for: .cpu, in: defaults) // ignore unsupported write

        let reopened = try XCTUnwrap(UserDefaults(suiteName: suite))
        XCTAssertEqual(WidgetColor.saved(for: .cpu, in: reopened), .utilization)
        XCTAssertEqual(WidgetColor.saved(for: .ram, in: reopened), .pressure)
        XCTAssertEqual(WidgetColor.saved(for: .network, in: reopened), .orange)
        XCTAssertEqual(WidgetColor.saved(for: .sensors, in: reopened), .automatic)
        for raw in ["pressure", "unrecognized"] {
            reopened.set(raw, forKey: "Network_widgetColor")
            XCTAssertEqual(WidgetColor.saved(for: .network, in: reopened), .automatic)
        }
    }

    // Stats Kit/extensions.swift usageColor(): inclusive ends; RAM's 80/95 override
    // in Modules/RAM/main.swift applies only to its bar (not Mini or LineChart).
    @MainActor func testUtilizationBandsAndMissingValues() {
        for (value, expected): (Double?, NSColor) in [
            (0, UtilizationPalette.low), (0.6, UtilizationPalette.low), (0.6.nextUp, UtilizationPalette.medium),
            (0.8, UtilizationPalette.medium), (0.8.nextUp, UtilizationPalette.high), (1, UtilizationPalette.high),
            (nil, .labelColor), (-0.01, .labelColor), (.nan, .labelColor), (.infinity, .labelColor),
        ] {
            XCTAssertEqual(WidgetColor.utilization.foreground(for: .mini, usage: value, pressure: nil), expected)
        }
        let widget = MenuBarWidget(module: .cpu)
        XCTAssertTrue(widget.setColor(.utilization))
        XCTAssertTrue(widget.update(.cpu(usage: 0.6)))
        let size = widget.intrinsicContentSize
        XCTAssertTrue(widget.update(.cpu(usage: 0.6.nextUp))) // same "60%", new color
        XCTAssertFalse(widget.update(.cpu(usage: 0.602)))
        XCTAssertEqual(widget.displayText, "60%")
        XCTAssertTrue(widget.update(.cpu(usage: 0.8)))
        XCTAssertTrue(widget.update(.cpu(usage: 0.8.nextUp)))
        XCTAssertFalse(widget.update(.cpu(usage: 0.801)))
        XCTAssertEqual(widget.displayText, "80%")
        XCTAssertEqual(widget.intrinsicContentSize, size)
        XCTAssertFalse(widget.setColor(.pressure))
        XCTAssertEqual(widget.color, .utilization)
    }

    // Stats Kit/types.swift RAMPressure.pressureColor(). An absent pressure is not normal.
    @MainActor func testPressureChangesIndependentOfUsageAndStyle() throws {
        let widget = MenuBarWidget(module: .ram)
        widget.update(.ram(usage: 0.58, pressure: .warning))
        widget.setColor(.pressure)
        widget.setStyle(.lineChart)
        let chart = try XCTUnwrap(widget.subviews.compactMap { $0 as? HistoryChartView }.first)
        XCTAssertEqual(chart.strokeColor, .systemOrange)
        widget.setColor(.automatic)
        XCTAssertEqual(chart.strokeColor, .controlAccentColor)
        XCTAssertEqual(chart.displayText, "58%")
        widget.setColor(.pressure)
        widget.setStyle(.icon)
        let icon = try XCTUnwrap(widget.subviews.compactMap { $0 as? NSImageView }.first)
        XCTAssertEqual(icon.contentTintColor, .systemOrange)
        XCTAssertTrue(widget.update(.ram(usage: 0.58, pressure: .critical)))
        XCTAssertEqual(icon.contentTintColor, .systemRed)
        XCTAssertFalse(widget.update(.ram(usage: 0.6, pressure: .critical)))
        XCTAssertTrue(widget.update(.ram(usage: 0.6)))
        XCTAssertEqual(icon.contentTintColor, .labelColor)
        XCTAssertTrue(widget.update(.ram(usage: 0.6, pressure: .normal)))
        XCTAssertEqual(icon.contentTintColor, .systemGreen)
        XCTAssertTrue(widget.update(.ram(usage: -1, pressure: .normal)))
        XCTAssertEqual(icon.contentTintColor, .labelColor)
    }

    @MainActor func testUnchangedDirectionColorsDoNotRedraw() {
        let widget = MenuBarWidget(module: .network)
        widget.update(.network(uploadBytesPerSecond: 1023, downloadBytesPerSecond: 0))
        widget.setColor(.monochrome)
        XCTAssertFalse(widget.update(.network(uploadBytesPerSecond: 1024, downloadBytesPerSecond: 0)))
        widget.setColor(.automatic)
        XCTAssertTrue(widget.update(.network(uploadBytesPerSecond: 1023, downloadBytesPerSecond: 0)))
    }
}
