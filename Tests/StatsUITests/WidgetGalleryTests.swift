import AppKit
import StatsUI
import XCTest

final class WidgetGalleryTests: XCTestCase {
    // Styles, raw identifiers and order from Stats d57b39db Modules/*/config.plist.
    func testReferenceGallery() {
        let styles: [WidgetModule: String] = [
            .cpu: "label mini line_chart bar_chart pie_chart tachometer icon",
            .gpu: "label mini line_chart bar_chart tachometer text icon",
            .ram: "label mini line_chart bar_chart pie_chart memory tachometer text state icon",
            .disk: "label mini bar_chart pie_chart memory speed network_chart text icon",
            .network: "label speed network_chart state text icon",
            .sensors: "label mini sensors bar_chart icon",
            .battery: "label mini bar_chart battery battery_details icon text",
            .bluetooth: "label sensors icon", .clock: "label sensors icon"
        ]
        XCTAssertEqual(Set(styles.keys), Set(WidgetModule.allCases))
        for (module, raw) in styles { XCTAssertEqual(module.styles.map(\.rawValue).joined(separator: " "), raw) }
        XCTAssertEqual(WidgetModule.battery.defaultStyle, .battery)
        XCTAssertEqual(WidgetModule.bluetooth.defaultStyle, .stack)
        XCTAssertEqual(WidgetModule.clock.defaultStyle, .stack)
    }

    @MainActor func testIndependentRatesAndMissingMeasurements() {
        let disk = MenuBarWidget(module: .disk, style: .speed)
        let sample = WidgetMeasurement.moduleValue(module: .disk, text: "41 GB", lines: ["41 GB", "59 GB"],
                                                  fraction: 0.59, readRate: 2e6, writeRate: nil)
        disk.update(sample)
        XCTAssertEqual(disk.spokenValue, "Write Unavailable, read 2.0 MB/s")
        disk.setStyle(.networkChart)
        XCTAssertEqual(disk.displayText, "Write —, read 2.0 MB/s")
        disk.setStyle(.memory)
        XCTAssertEqual(disk.displayText, "Free 41 GB, used 59 GB")
        disk.setStyle(.pieChart)
        XCTAssertEqual(disk.displayText, "59%")
        for bad in [Double.nan, .infinity, -0.01, 1.01] {
            disk.update(.moduleValue(module: .disk, text: nil, lines: [], fraction: bad, readRate: nil, writeRate: nil))
            XCTAssertEqual(disk.spokenValue, "Unavailable")
        }
        let network = MenuBarWidget(module: .network, style: .state)
        network.update(.network(uploadBytesPerSecond: 0, downloadBytesPerSecond: 0))
        XCTAssertEqual(network.spokenValue, "Unavailable")
        network.update(.network(uploadBytesPerSecond: 0, downloadBytesPerSecond: 0, connected: true))
        XCTAssertEqual(network.spokenValue, "Connected")
    }

    @MainActor func testPerStylePreferencesApplyWithoutAnotherRead() throws {
        let suite = "WidgetGallery.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let bar = MenuBarWidget(module: .cpu, style: .barChart, defaults: defaults)
        bar.update(.cpu(usage: 0.12, cores: [nil, .infinity, 0.75]))
        XCTAssertEqual(bar.displayText, "12%")
        let width = bar.intrinsicContentSize.width
        defaults.set(true, forKey: WidgetOption.perCore.key(for: .cpu, style: .barChart))
        XCTAssertTrue(bar.reloadAppearance())
        XCTAssertGreaterThan(bar.intrinsicContentSize.width, width)
        XCTAssertEqual(bar.spokenValue, "Unavailable, Unavailable, 75%")
        XCTAssertFalse(bar.reloadAppearance())
        bar.setColor(.blue)
        defaults.set("orange", forKey: WidgetColor.overrideKey(module: .cpu, style: .barChart))
        XCTAssertTrue(bar.reloadAppearance())
        XCTAssertEqual(bar.color, .orange)
        bar.setStyle(.mini)
        XCTAssertEqual(bar.color, .blue)
        XCTAssertEqual(bar.displayText, "12%")

        let speed = MenuBarWidget(module: .network, style: .speed, defaults: defaults)
        speed.update(.network(uploadBytesPerSecond: 2e6, downloadBytesPerSecond: .infinity,
                              uploadText: "16.00 Mb/s", downloadText: "0.00 Mb/s"))
        XCTAssertEqual(speed.spokenValue, "Upload 16.00 Mb/s, download Unavailable")
        let unitWidth = speed.intrinsicContentSize.width
        defaults.set(false, forKey: WidgetOption.units.key(for: .network, style: .speed))
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertLessThan(speed.intrinsicContentSize.width, unitWidth)
        XCTAssertEqual(speed.spokenValue, "Upload 16.00 Mb/s, download Unavailable")
    }

    // Stats' PieChartView is a filled disk; TachometerGraphView is a filled semicircle.
    @MainActor func testGaugeSilhouettesAtBothBackingScales() throws {
        let suite = "WidgetDrawing.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func coveredPixels(_ style: MenuBarStyle, scale: Int) throws -> Int {
            let widget = MenuBarWidget(module: .cpu, style: style, defaults: defaults)
            widget.update(.cpu(usage: 0.44, system: 0.16, user: 0.28))
            widget.setFrameSize(widget.intrinsicContentSize)
            let w = Int(widget.frame.width) * scale, h = Int(widget.frame.height) * scale
            let bitmap = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                                 bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            bitmap.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
            widget.draw(widget.bounds)
            NSGraphicsContext.restoreGraphicsState()
            let bytes = try XCTUnwrap(bitmap.data?.assumingMemoryBound(to: UInt8.self))
            return stride(from: 3, to: w * h * 4, by: 4).filter { bytes[$0] > 0 }.count
        }
        for scale in [1, 2] {
            let pie = try coveredPixels(.pieChart, scale: scale)
            let tachometer = try coveredPixels(.tachometer, scale: scale)
            XCTAssertGreaterThan(pie, 180 * scale * scale)
            XCTAssertEqual(Double(tachometer) / Double(pie), 0.5, accuracy: 0.06)
        }
    }
}
