import AppKit
import XCTest
@testable import StatsUI

// Defaults, direction order and the 1024 B/s color boundary from Stats d57b39db
// Kit/Widgets/Speed.swift and Modules/{Net,Disk}/config.plist.
final class SpeedWidgetTests: XCTestCase {
    @MainActor func testDirectionsAndLayoutReuseSampleIncludingUnavailable() throws {
        let suite = "SpeedWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let speed = MenuBarWidget(module: .disk, style: .speed, defaults: defaults)
        let sample = WidgetMeasurement.moduleValue(module: .disk, text: nil, lines: [], fraction: nil,
                                                  readRate: 2e6, writeRate: .nan, writeText: "123 KB/s")
        speed.update(sample)
        XCTAssertEqual(speed.spokenValue, "Write Unavailable, read 2.0 MB/s")
        let stackedWidth = speed.intrinsicContentSize.width
        defaults.set(true, forKey: "Disk_speed_reverseOrder")
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertEqual(speed.spokenValue, "Read 2.0 MB/s, write Unavailable")
        defaults.set("oneRow", forKey: "Disk_speed_mode")
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertGreaterThan(speed.intrinsicContentSize.width, stackedWidth)
        defaults.set("o", forKey: "Disk_speed_displayValue")
        defaults.set(false, forKey: "Disk_speed_value")
        defaults.set("arrows", forKey: "Disk_speed_icon")
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertEqual(speed.accessibilityValue() as? String, "Write Unavailable")
        XCTAssertLessThan(speed.intrinsicContentSize.width, stackedWidth)
        defaults.set("none", forKey: "Disk_speed_icon")
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertGreaterThan(speed.intrinsicContentSize.width, 30, "No pictogram must leave the numeric value visible")
        defaults.set("i", forKey: "Disk_speed_displayValue")
        XCTAssertTrue(speed.reloadAppearance())
        XCTAssertEqual(speed.spokenValue, "Read 2.0 MB/s")
        XCTAssertFalse(speed.update(.moduleValue(module: .disk, text: nil, lines: [], fraction: nil,
                                                readRate: 2e6, writeRate: 1.5e6)), "Hidden direction does not redraw")
    }

    @MainActor func testIndependentInksAndActivityBoundary() throws {
        let suite = "SpeedWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func face(_ output: Double = 1024, _ input: Double = 1024) -> SpeedWidgetFace {
            SpeedWidgetFace(.network, sample: .network(uploadBytesPerSecond: output, downloadBytesPerSecond: input),
                            options: SpeedWidgetOptions(.network, in: defaults), units: true, tint: .labelColor, automatic: true)
        }
        XCTAssertEqual(face().options.icon, .dots)
        XCTAssertEqual(SpeedWidgetOptions(.disk, in: defaults).icon, .chars)
        XCTAssertEqual(face(1023).rows.map(\.iconInk), [.labelColor, .systemBlue])
        XCTAssertEqual(face().rows.map(\.iconInk), [.systemRed, .systemBlue])
        defaults.set("pink", forKey: "Network_speed_downloadColor")
        defaults.set("green", forKey: "Network_speed_uploadColor")
        defaults.set("transparent", forKey: "Network_speed_iconColor")
        defaults.set("constant", forKey: "Network_speed_valueColor")
        XCTAssertEqual(face(1024, 1).rows.map(\.iconInk), [.systemGreen, .clear])
        XCTAssertEqual(face(1024, 1).rows.map(\.valueInk), [.systemGreen, .systemPink])
        defaults.set(true, forKey: "Network_speed_monochrome")
        XCTAssertEqual(face().rows.map(\.iconInk), [NSColor(white: 145/255, alpha: 1), NSColor(white: 113/255, alpha: 1)])
        XCTAssertEqual(face(.infinity).rows[0].rate, "—")
        XCTAssertEqual(face(.infinity).rows[0].valueInk, .labelColor)
    }

    @MainActor func testValueMovesWithinItsReservedColumn() throws {
        let suite = "SpeedWidget.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("o", forKey: "Network_speed_displayValue")
        defaults.set("none", forKey: "Network_speed_icon")
        let speed = MenuBarWidget(module: .network, defaults: defaults)
        speed.update(.network(uploadBytesPerSecond: 0, downloadBytesPerSecond: 0))
        let width = Int(speed.intrinsicContentSize.width)
        func firstPixel(_ alignment: String) throws -> Int {
            defaults.set(alignment, forKey: "Network_speed_valueAlignment")
            speed.reloadAppearance()
            speed.setFrameSize(speed.intrinsicContentSize)
            let bitmap = try XCTUnwrap(CGContext(data: nil, width: width, height: 22, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
            speed.draw(speed.bounds)
            NSGraphicsContext.restoreGraphicsState()
            let pixels = try XCTUnwrap(bitmap.data?.assumingMemoryBound(to: UInt8.self))
            return try XCTUnwrap((0..<width).first { x in (0..<22).contains { y in pixels[(y * width + x) * 4 + 3] > 32 } })
        }
        let left = try firstPixel("left"), center = try firstPixel("center"), right = try firstPixel("right")
        XCTAssertLessThan(left, center)
        XCTAssertLessThan(center, right)
        XCTAssertEqual(Int(speed.intrinsicContentSize.width), width)
    }
}
