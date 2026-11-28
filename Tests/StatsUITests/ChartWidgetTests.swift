import AppKit
import XCTest
@testable import StatsUI

@MainActor final class ChartWidgetTests: XCTestCase {
    // Stats d57b39d: Kit/widgets/{LineChart,NetworkChart}.swift widths and Kit/plugins/Charts.swift scaleValue.
    func testReferenceWidthsScaleAndRetainedSamples() throws {
        let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let widget = MenuBarWidget(module: .cpu, style: .lineChart, defaults: defaults)
        let chart = try XCTUnwrap(widget.subviews.compactMap { $0 as? HistoryChartView }.first)
        for _ in 0..<60 { widget.update(.cpu(usage: 0.25)) }
        for (count, width) in [(30, 24), (60, 32), (90, 42), (120, 52)] {
            defaults.set(count, forKey: "CPU_line_chart_historyCount")
            XCTAssertTrue(widget.reloadAppearance())
            XCTAssertEqual(chart.capacity, count)
            XCTAssertEqual(widget.intrinsicContentSize.width, CGFloat(width + 6))
            XCTAssertEqual(widget.displayText, "25%")
            if count == 30 { XCTAssertFalse(widget.update(.cpu(usage: 0.25))) }
            else { XCTAssertTrue(widget.update(.cpu(usage: 0.25))) } // Expanded slots are missing, never zero.
        }
        defaults.set(true, forKey: "CPU_line_chart_label")
        defaults.set(true, forKey: "CPU_line_chart_value")
        widget.reloadAppearance()
        XCTAssertEqual(widget.intrinsicContentSize.width, 52 + 9 + 6)
        XCTAssertTrue(chart.options.contains(.value))
        widget.update(.cpu(usage: .nan))
        XCTAssertEqual(widget.spokenValue, "Unavailable")

        typealias Scale = ChartWidgetOptions.Scale
        for (scale, expected): (Scale, Double) in [(.none, 0.0625), (.linear, 0.125), (.square, sqrt(0.125)),
                                                   (.cube, 0.5), (.logarithmic, log(6.25) / log(50))] {
            XCTAssertEqual(scale.fraction(0.0625, peak: 0.5, floor: 0.01), expected, accuracy: 0.000001)
            XCTAssertEqual(scale.fraction(0, peak: 0, floor: 0.01), 0)
        }
    }

    // Render the actual chart paths at 2x. A missing slot must break both the line AND the area fill.
    func testLineFillGapsGradientFrameAndValue() throws {
        let chart = HistoryChartView(capacity: 5)
        chart.strokeColor = .red
        chart.options = []
        chart.boxColor = .clear
        chart.setFrameSize(NSSize(width: 40, height: 22))
        for point: Double? in [1, 1, .infinity, 1, 1] { chart.append(point) }
        let solid = try Pixels(chart)
        XCTAssertGreaterThan(solid.at(5, 6).alpha, 245)
        XCTAssertEqual(solid.at(20, 6).alpha, 0)
        chart.options = [.gradientFill]
        let gradient = try Pixels(chart)
        XCTAssertLessThan(gradient.at(5, 6).alpha, solid.at(5, 6).alpha)
        XCTAssertGreaterThan(gradient.at(5, 16).alpha, gradient.at(5, 6).alpha)
        chart.options = [.frame]
        let framed = try Pixels(chart)
        XCTAssertGreaterThan(framed.at(20, 2).alpha, 0)
        XCTAssertEqual(framed.at(20, 6).alpha, 0)
        chart.boxColor = .black
        chart.options = [.box]
        XCTAssertEqual(try Pixels(chart).at(20, 6).alpha, 255)
        chart.reset()
        chart.boxColor = .clear
        chart.options = [.value]
        XCTAssertGreaterThan(try Pixels(chart).inkPixels, 0, "Missing current value is drawn as a dash")
    }

    func testActivityColorsDirectionsAndIndependentGaps() throws {
        let suite = UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("green", forKey: "Network_network_chart_uploadColor")
        defaults.set("blue", forKey: "Network_network_chart_downloadColor")
        defaults.set(false, forKey: "Network_network_chart_gradientFill")
        defaults.set(30, forKey: "Network_network_chart_historyCount")
        let widget = MenuBarWidget(module: .network, style: .networkChart, defaults: defaults)
        for i in 0..<30 {
            widget.update(.network(uploadBytesPerSecond: (10..<20).contains(i) ? -.infinity : 1e3,
                                   downloadBytesPerSecond: 1e7))
        }
        XCTAssertEqual(widget.intrinsicContentSize.width, 22 + 6)
        let upper = try Pixels(widget)
        XCTAssertGreaterThan(upper.at(8, 14).green, upper.at(8, 14).blue)
        XCTAssertEqual(upper.at(14, 14).alpha, 0)
        XCTAssertGreaterThan(upper.at(14, 7).blue, upper.at(14, 7).green)
        defaults.set(true, forKey: "Network_network_chart_reverseOrder")
        XCTAssertTrue(widget.reloadAppearance())
        let lower = try Pixels(widget)
        XCTAssertEqual(lower.at(14, 7).alpha, 0)
        XCTAssertGreaterThan(lower.at(14, 14).blue, lower.at(14, 14).green)
    }
}

@MainActor private struct Pixels {
    let bytes: [UInt8]
    let width, height: Int

    init(_ view: NSView) throws {
        width = Int(view.bounds.width) * 2; height = Int(view.bounds.height) * 2
        let bitmap = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                             bytesPerRow: 4 * width, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.scaleBy(x: 2, y: 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
        view.draw(view.bounds)
        NSGraphicsContext.restoreGraphicsState()
        let data = try XCTUnwrap(bitmap.data?.assumingMemoryBound(to: UInt8.self))
        bytes = Array(UnsafeBufferPointer(start: data, count: 4 * width * height))
    }

    var inkPixels: Int { stride(from: 3, to: bytes.count, by: 4).filter { bytes[$0] > 0 }.count }

    func at(_ x: Int, _ y: Int) -> (green: UInt8, blue: UInt8, alpha: UInt8) {
        let offset = 4 * ((height - 1 - 2 * y) * width + 2 * x)
        return (bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
    }
}
