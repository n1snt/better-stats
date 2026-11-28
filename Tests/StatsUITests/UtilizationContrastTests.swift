import AppKit
import XCTest
@testable import StatsUI

final class UtilizationContrastTests: XCTestCase {
    @MainActor func testAllBandsOnMenuAndChartSurfaces() throws {
        // Opaque gray samples approximate light/dark menu materials; the chart
        // uses the actual resolved AppKit box color. Ratios use WCAG sRGB luminance.
        let widget = MenuBarWidget(module: .cpu, style: .lineChart)
        widget.setColor(.utilization)
        let chart = try XCTUnwrap(widget.subviews.compactMap { $0 as? HistoryChartView }.first)
        let light: [NSAppearance.Name] = [.aqua, .vibrantLight, .accessibilityHighContrastAqua, .accessibilityHighContrastVibrantLight]
        let dark: [NSAppearance.Name] = [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua, .accessibilityHighContrastVibrantDark]
        for name in light + dark {
            let isDark = dark.contains(name)
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            let gray: CGFloat = isDark ? 0x38 / 255.0 : 0xe6 / 255.0
            let menu = NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1)
            appearance.performAsCurrentDrawingAppearance {
                for fraction in [0.25, 0.75, 0.95] {
                    widget.update(.cpu(usage: fraction))
                    let text = WidgetColor.utilization.foreground(for: .mini, usage: fraction, pressure: nil)
                    XCTAssertGreaterThanOrEqual(contrast(text, menu), 4.5, "\(fraction) in \(name)")
                    XCTAssertGreaterThanOrEqual(contrast(chart.strokeColor, chart.boxColor), 3, "\(fraction) in \(name)")
                }
            }
        }
        widget.setColor(.red)
        XCTAssertEqual(chart.boxColor, .labelColor)
        XCTAssertEqual(chart.strokeColor, .systemRed)
    }

    private func contrast(_ a: NSColor, _ b: NSColor) -> CGFloat {
        func luminance(_ color: NSColor) -> CGFloat {
            guard let rgb = color.usingColorSpace(.sRGB), rgb.alphaComponent == 1 else {
                XCTFail("Expected an opaque sRGB color"); return .nan
            }
            func linear(_ c: CGFloat) -> CGFloat { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(rgb.redComponent) + 0.7152 * linear(rgb.greenComponent) + 0.0722 * linear(rgb.blueComponent)
        }
        let x = luminance(a), y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
