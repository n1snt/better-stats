import AppKit
import Testing
@testable import PopupUI

@Test func invalidDashboardMeasurementsDoNotBecomeZeroOrPartialRings() {
    for usage in [Double.nan, .infinity, -0.01, 1.01] {
        let summary = PopupSummary(title: "CPU usage", usage: usage, segments: [.init(0.5, .red)], details: [])
        #expect(summary.usage == nil)
        #expect(summary.segments.isEmpty)
    }
    for bad in [Double.nan, .infinity, -0.1, 0.9] {
        let summary = PopupSummary(title: "Memory usage", usage: 0.4,
                                   segments: [.init(0.4, .blue), .init(bad, .pink)], details: [])
        #expect(summary.usage == 0.4)
        #expect(summary.segments.isEmpty)
    }
}

// Stats Modules/CPU/popup.swift initDashboard and Kit/helpers.swift PopupDashboardDetailsRow:
// one ring, three symbol/value/caption rows. The sample readings are synthetic.
@Test @MainActor func dashboardRendersOffscreenAndClearsMissingData() throws {
    _ = NSApplication.shared
    let view = PopupSummaryView(frame: NSRect(x: 0, y: 0, width: 264, height: 90))
    let host = NSWindow(contentRect: view.bounds, styleMask: .borderless, backing: .buffered, defer: false)
    host.contentView = view
    let summary = PopupSummary(title: "CPU usage", usage: 0.375, segments: [.init(0.125, .red), .init(0.25, .blue)],
                               details: [.init("thermometer.variable", "Temperature", "43°C"),
                                         .init("waveform.path.ecg", "Frequency", nil), .init("clock", "Uptime", "1d")])
    view.update(summary)
    view.layoutSubtreeIfNeeded()
    let ring = try #require(view.subviews.first)
    #expect(ring.accessibilityLabel() == "CPU usage")
    #expect(ring.accessibilityValue() as? String == "38%")
    let rows = Array(view.subviews.dropFirst())
    #expect(rows.compactMap { $0.accessibilityLabel() } == ["Temperature", "Frequency", "Uptime"])
    #expect(rows[1].accessibilityValue() as? String == "Unavailable")
    for row in rows {
        #expect(view.bounds.contains(row.frame))
        #expect(row.frame.minX > ring.frame.maxX)
        #expect(row.subviews.compactMap { $0 as? NSImageView }.first?.image != nil)
        let fields = row.subviews.compactMap { $0 as? NSTextField }
        try #require(fields.count == 2)
        #expect(fields[0].frame.minX == fields[1].frame.minX)
        #expect(fields[0].frame.maxY <= fields[1].frame.minY + 1)
    }
    func coloredRingPixels() throws -> Int {
        let rep = try #require(ring.bitmapImageRepForCachingDisplay(in: ring.bounds))
        ring.cacheDisplay(in: ring.bounds, to: rep)
        var count = 0
        for x in stride(from: 0, to: rep.pixelsWide, by: 2) {
            for y in stride(from: 0, to: rep.pixelsHigh, by: 2) {
                if let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   color.alphaComponent > 0.5, color.saturationComponent > 0.5 { count += 1 }
            }
        }
        return count
    }
    #expect(try coloredRingPixels() > 15)
    view.update(summary)
    #expect(Array(view.subviews.dropFirst()) == rows)

    // Stats Modules/RAM/popup.swift initDashboard and renderLoad, with synthetic readings.
    let memory = PopupSummary(title: "Memory usage", usage: 0.75,
                              segments: [.init(0.5, .blue), .init(0.125, .orange), .init(0.125, .pink)],
                              details: [.init("memorychip", "Usage", "12 GB"), .init("waveform.path.ecg", "Memory pressure", nil),
                                        .init("clock", "SWAP", "0 B")])
    view.update(memory)
    #expect(Array(view.subviews.dropFirst()) == rows)
    #expect(ring.accessibilityLabel() == "Memory usage")
    #expect(ring.accessibilityValue() as? String == "75%")
    #expect(rows[2].accessibilityValue() as? String == "0 B")
    #expect(try coloredRingPixels() > 15)

    view.update(.init(title: memory.title, usage: nil, segments: memory.segments,
                      details: [.init("memorychip", "Usage", nil)]))
    view.layoutSubtreeIfNeeded()
    #expect(view.subviews.count == 2)
    #expect(view.subviews.first === ring)
    #expect(ring.accessibilityValue() as? String == "Unavailable")
    #expect(view.subviews.last?.accessibilityValue() as? String == "Unavailable")
    #expect(try coloredRingPixels() == 0)
}
