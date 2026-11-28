import AppKit
@testable import StatsUI
import XCTest

final class WidgetBreakdownTests: XCTestCase {
    // Raw keys and the E/P/S order are from Stats Modules/CPU/{main,settings}.swift at d57b39db.
    @MainActor func testCPUCoreThreadClusterAndSplitModes() throws {
        let suite = "CPUBar.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bar = MenuBarWidget(module: .cpu, style: .barChart, defaults: defaults)
        bar.update(.cpu(usage: 0.5, system: 0.125, user: 0.375, cores: [0.4, nil], logicalCores: [0.1, 0.7, nil, 0.6],
                        clusters: [.init(.efficiency, 0.25), .init(.super, .nan)]))
        defaults.set(true, forKey: "CPU_usagePerCore")
        bar.reloadAppearance()
        XCTAssertEqual(bar.spokenValue, "40%, Unavailable")
        defaults.set(true, forKey: "CPU_hyperhreading")
        bar.reloadAppearance()
        XCTAssertEqual(bar.spokenValue, "10%, 70%, Unavailable, 60%")
        defaults.set(false, forKey: "CPU_usagePerCore")
        defaults.set(true, forKey: "CPU_clustersGroup")
        bar.reloadAppearance()
        XCTAssertEqual(bar.spokenValue, "Efficiency 25%, Super Unavailable")
        defaults.set(false, forKey: "CPU_clustersGroup")
        defaults.set(true, forKey: "CPU_splitValue")
        bar.reloadAppearance()
        XCTAssertEqual(bar.spokenValue, "50%, system 13%, user 38%")
        XCTAssertTrue(bar.update(.cpu(usage: 0.5, system: 0.375, user: 0.125))) // Slices move, total stays still.
        defaults.set(true, forKey: "CPU_clustersGroup")
        bar.reloadAppearance()
        XCTAssertEqual(bar.spokenValue, "Unavailable") // Don't claim P-cores when topology is unknown.
    }

    @MainActor func testRAMBreakdownUsesExistingChartColorKeys() throws {
        let suite = "RAMBar.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "RAM_splitValue")
        defaults.set("secondPurple", forKey: "RAM_wiredColor")
        let bar = MenuBarWidget(module: .ram, style: .barChart, defaults: defaults)
        bar.update(.ram(usage: 0.5, segments: [0.3, 0.1, 0.1]))
        XCTAssertTrue(bar.update(.ram(usage: 0.5, segments: [0.125, 0.125, 0.25])))
        XCTAssertEqual(bar.displayText, "50%")
        bar.update(.ram(usage: 0.5, segments: [0.3, 0.2, .nan]))
        XCTAssertEqual(bar.spokenValue, "Unavailable")
        let palette = WidgetChartPalette(module: .ram, style: .barChart, defaults: defaults)
        XCTAssertEqual(palette.segments, [.systemBlue, .systemPurple, .systemPink])
        defaults.set("secondRed", forKey: "RAM_wiredColor")
        XCTAssertTrue(bar.reloadAppearance())
    }

    // Variables match the replacement switch in Stats Modules/RAM/main.swift. Missing swap isn't zero.
    @MainActor func testRAMTextTemplateReformatsLastSample() throws {
        let suite = "RAMText.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let widget = MenuBarWidget(module: .ram, style: .text, defaults: defaults)
        let fields = RAMWidgetText(sizes: [.used: 1_073_741_824, .total: 2_147_483_648, .active: -1],
                                   swapins: 11, swapouts: 13, pressure: .warning, percentage: 65)
        widget.update(.ram(usage: 0.5, pressure: .warning, textFields: fields))
        XCTAssertEqual(widget.displayText, "1 GB/2 GB (warning)")
        defaults.set("$mem.swapins/$mem.swapouts • $pressure.level $pressure.percentage • $swap.free $mem.active $other",
                     forKey: RAMWidgetText.key)
        XCTAssertTrue(widget.reloadAppearance())
        XCTAssertEqual(widget.displayText, "11/13 • 2 65% • — — $other")
        defaults.set("$mem.usedExtra $mem.used $mem.used", forKey: RAMWidgetText.key)
        widget.reloadAppearance()
        XCTAssertEqual(widget.displayText, "$mem.usedExtra 1 GB 1 GB")
        XCTAssertFalse(RAMWidgetText.isValid(String(repeating: "°", count: 129)))
        XCTAssertFalse(RAMWidgetText.isValid("two\nlines"))
        XCTAssertEqual(RAMWidgetText.bytes(0), "0 KB")
        XCTAssertNil(RAMWidgetText.bytes(-1))
        widget.update(nil)
        XCTAssertEqual(widget.spokenValue, "Unavailable")
    }
}
